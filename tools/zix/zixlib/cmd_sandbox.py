"""`zix sandbox` - disposable sandboxes for agent work.

Two backends, both repo-aware:

container (default)  podman or docker
    The default image is omnibin's: every binary nixpkgs ever shipped, mounted
    lazily from the cache. An agent sandbox wants exactly that - nothing to
    install, everything available - and zix only has to add the two things the
    container needs (``/dev/fuse`` and ``SYS_ADMIN``, from zix.json), the
    workspace mount, and an optional agent-config mount.

smolvm  a libkrun microVM with its own kernel
    Hardware isolation, an OCI image, the host workspace mounted in, and three
    verbs a container cannot offer: ``branch`` forks a running sandbox into a
    copy-on-write child, ``checkpoint`` saves one (RAM included) to a portable
    file, and ``resume`` starts a machine from that file. Needs ``/dev/kvm``.

Subcommands:

    sandbox run [--backend B] [--image IMG] [--agent NAME] [--detach] [--keep]
    sandbox ls [-a] [--backend B]
    sandbox exec [NAME] [--backend B] [-- CMD...]
    sandbox rm [NAME | --all] [--backend B]
    sandbox branch SOURCE [--name NAME]
    sandbox checkpoint [NAME] [-o PATH]
    sandbox resume CHECKPOINT [--name NAME]

The smolvm backend runs the workload as root by default, the way a container
does. Pass ``--user UID[:GID]`` when the workload should match the owner of the
workspace mount; Nix inside the guest then refuses a git tree it does not own,
so Nix work wants root plus a chown inside the guest.
"""

import os
import re
import shutil
import time
from pathlib import Path

from . import tools
from .util import ZixError


def _slug(text):
    return re.sub(r"[^a-z0-9_.-]+", "-", text.lower()).strip("-") or "sandbox"


def _prefix(ctx):
    return ctx.cfg.sandbox.get("name_prefix", "zix-")


def _backend(ctx, requested):
    """Which backend to use: the flag, else zix.json, else a container."""
    choice = requested or ctx.cfg.sandbox.get("backend", "container")
    if choice == "auto":
        if Path("/dev/kvm").exists() and "smolvm" in ctx.cfg.tools:
            return "smolvm"
        return "container"
    if choice not in ("container", "smolvm"):
        raise ZixError(
            "unknown sandbox backend %r (use container or smolvm)" % choice)
    return choice


def _smolvm(ctx, extra, capture=False, check=True):
    return tools.run_tool(ctx, "smolvm", extra, mutating=True,
                          capture=capture, check=check)


def _checkpoint_dir():
    base = os.environ.get("XDG_STATE_HOME") or str(
        Path.home() / ".local" / "state")
    return Path(base) / "zix" / "checkpoints"


def _smolvm_image(ctx, args):
    return (getattr(args, "image", None)
            or ctx.cfg.sandbox.get("smolvm_image",
                                   "docker.io/library/alpine:latest"))


def _smolvm_user(args):
    return ["--user", args.user] if getattr(args, "user", None) else []


def smolvm_run_argv(name, workspace, workdir, image, cmds, user):
    """Ephemeral `smolvm machine run` argv (pure, unit-tested)."""
    argv = ["machine", "run", "--net",
            "-v", "%s:%s" % (workspace, workdir)]
    if user:
        argv += ["--user", user]
    argv += ["--image", image]
    if not cmds:
        argv += ["-i", "-t"]
    return argv + list(cmds)


def smolvm_create_argv(name, workspace, workdir, image, user):
    """`smolvm machine create` argv for a persistent sandbox."""
    argv = ["machine", "create", "--name", name, "--net",
            "-v", "%s:%s" % (workspace, workdir)]
    if user:
        argv += ["--user", user]
    return argv + ["--image", image]


def smolvm_start_argv(name):
    """A persistent sandbox is branchable, so `branch` works on it."""
    return ["machine", "start", "--name", name, "--branchable"]


# --- container backend -----------------------------------------------------

def _container_runtime(ctx):
    configured = ctx.cfg.sandbox.get("runtime", "auto")
    if configured in ("podman", "docker"):
        if shutil.which(configured) is None:
            raise ZixError("%s is configured but not on PATH" % configured)
        return configured
    for candidate in ("podman", "docker"):
        if shutil.which(candidate):
            return candidate
    raise ZixError("no container runtime found (install podman or docker)")


def _agent_mounts(ctx, agent):
    if not agent:
        return []
    table = ctx.cfg.sandbox.get("agent_mounts", {}).get(agent)
    if table is None:
        known = ", ".join(sorted(ctx.cfg.sandbox.get("agent_mounts", {})))
        raise ZixError("unknown agent %r (configured: %s)" % (agent, known))
    mounts = []
    for host, container in table:
        host_path = Path(os.path.expanduser(host))
        if not host_path.exists():
            ctx.ui.warn("skipping mount %s (does not exist)" % host_path)
            continue
        mounts += ["-v", "%s:%s" % (host_path, container)]
    return mounts


def _run_container(ctx, args):
    runtime = _container_runtime(ctx)
    sandbox = ctx.cfg.sandbox
    workspace = str(Path(args.workspace or os.getcwd()).resolve())
    workdir = sandbox.get("workdir", "/workspace")
    name = args.name or (_prefix(ctx) + _slug(Path(workspace).name))
    argv = [runtime, "run"]
    if not args.detach:
        argv += ["-it"]
    if not args.keep:
        argv += ["--rm"]
    argv += ["--name", name, "-v", "%s:%s" % (workspace, workdir),
             "-w", workdir]
    argv += list(sandbox.get("run_args", []))
    argv += _agent_mounts(ctx, args.agent)
    argv += [args.image or sandbox.get("image", "docker.io/library/debian:stable")]
    argv += list(args.cmds)
    if args.detach:
        ctx.ui.note("starting detached as %s; attach with "
                    "`zix sandbox exec %s`" % (name, name))
    ctx.runner.run(argv, cwd=ctx.cfg.repo, mutating=True)
    return 0


# --- smolvm backend --------------------------------------------------------

def _run_smolvm(ctx, args):
    workspace = str(Path(args.workspace or os.getcwd()).resolve())
    workdir = ctx.cfg.sandbox.get("workdir", "/workspace")
    image = _smolvm_image(ctx, args)
    name = args.name or (_prefix(ctx) + _slug(Path(workspace).name))
    if not (args.detach or args.keep):
        _smolvm(ctx, smolvm_run_argv(
            name=name, workspace=workspace, workdir=workdir, image=image,
            cmds=list(args.cmds), user=args.user))
        return 0
    # Persistent sandboxes start branchable, so `branch` and `checkpoint` work
    # on them. The workload is launched on the machine itself, not as the run
    # command, or there would be nothing left to branch.
    _smolvm(ctx, smolvm_create_argv(
        name=name, workspace=workspace, workdir=workdir, image=image,
        user=args.user))
    _smolvm(ctx, smolvm_start_argv(name))
    if args.cmds:
        _smolvm(ctx, ["machine", "exec", "--name", name, "--"]
                + list(args.cmds))
    ctx.ui.note("started detached as %s; attach with "
                "`zix sandbox exec %s`" % (name, name))
    return 0


def _smolvm_names(ctx, prefix):
    result = _smolvm(ctx, ["machine", "ls"], capture=True, check=False)
    names = []
    for line in (result.stdout or "").splitlines():
        fields = line.split()
        if fields and fields[0].startswith(prefix):
            names.append(fields[0])
    return names


def _ls_smolvm(ctx, args):
    result = _smolvm(ctx, ["machine", "ls"], capture=True)
    prefix = _prefix(ctx)
    lines = (result.stdout or "").splitlines()
    if not lines:
        ctx.ui.say("no sandboxes")
        return 0
    header, rows = lines[0], lines[1:]
    rows = [line for line in rows if line.split() and
            line.split()[0].startswith(prefix)]
    if not rows:
        ctx.ui.say("no sandboxes")
        return 0
    ctx.ui.say(header)
    for line in rows:
        ctx.ui.say(line)
    return 0


def _exec_smolvm(ctx, args):
    prefix = _prefix(ctx)
    name = args.name
    if not name:
        names = _smolvm_names(ctx, prefix)
        if not names:
            raise ZixError("no running zix sandbox found (start one with "
                           "`zix sandbox run`)")
        name = names[-1]
    command = list(args.cmds) or ["bash"]
    _smolvm(ctx, ["machine", "exec", "--name", name, "--"] + command)
    return 0


def _rm_smolvm(ctx, args):
    prefix = _prefix(ctx)
    if args.all:
        names = _smolvm_names(ctx, prefix)
        if not names:
            ctx.ui.say("no sandboxes to remove")
            return 0
    elif args.name:
        names = [args.name]
    else:
        raise ZixError("give a sandbox name or --all")
    for name in names:
        _smolvm(ctx, ["machine", "delete", "--name", name,
                      "--cascade", "--force"], check=False)
    return 0


def _branch_smolvm(ctx, args):
    stamp = time.strftime("%H%M%S")
    name = args.name or (_prefix(ctx) + _slug(args.source) + "-b" + stamp)
    _smolvm(ctx, ["machine", "branch", "--from", args.source,
                  "--name", name])
    ctx.ui.say("branched %s -> %s" % (args.source, name))
    return 0


def _checkpoint_smolvm(ctx, args):
    prefix = _prefix(ctx)
    name = args.name
    if not name:
        names = _smolvm_names(ctx, prefix)
        if not names:
            raise ZixError("no sandbox to checkpoint (give a name)")
        name = names[-1]
    if args.output:
        out = Path(os.path.expanduser(args.output))
    else:
        out = _checkpoint_dir() / (name + "-" + time.strftime("%Y%m%dT%H%M%S")
                                   + ".checkpoint")
    if out.suffix != ".checkpoint":
        raise ZixError("checkpoint path must end in .checkpoint (smolvm "
                       "rejects anything else)")
    out.parent.mkdir(parents=True, exist_ok=True)
    # Every zix sandbox mounts its workspace, and smolvm refuses to checkpoint
    # a mounted machine unless the mounts are recorded by path.
    _smolvm(ctx, ["machine", "checkpoint", "--name", name, "-o", str(out),
                  "--host-mounts"])
    ctx.ui.say("checkpoint: %s" % out)
    return 0


def _resume_smolvm(ctx, args):
    path = Path(os.path.expanduser(args.checkpoint))
    if not path.exists():
        raise ZixError("checkpoint not found: %s" % path)
    name = args.name or (_prefix(ctx) + _slug(path.stem))
    workspace = str(Path(args.workspace or os.getcwd()).resolve())
    workdir = ctx.cfg.sandbox.get("workdir", "/workspace")
    # A checkpoint records the guest path of each host mount but refuses to
    # choose what this host shares, so the mount is stated again here.
    _smolvm(ctx, ["machine", "create", "--name", name, "--from", str(path),
                  "-v", "%s:%s" % (workspace, workdir)])
    _smolvm(ctx, ["machine", "start", "--name", name])
    ctx.ui.say("resumed %s as %s" % (path, name))
    return 0


# --- dispatch --------------------------------------------------------------

def _smolvm_available(ctx):
    return "smolvm" in ctx.cfg.tools and Path("/dev/kvm").exists()


def _live_smolvm(ctx, name):
    """True when `name` is one of our machines, not a container."""
    if not name or not _smolvm_available(ctx):
        return False
    if not name.startswith(_prefix(ctx)):
        return False
    return name in _smolvm_names(ctx, _prefix(ctx))


def _backend_for(ctx, args, name=None):
    """The backend for a command that targets an existing sandbox."""
    if args.backend in ("container", "smolvm"):
        return args.backend
    if _live_smolvm(ctx, name):
        return "smolvm"
    return _backend(ctx, args.backend)


def cmd_run(ctx, args):
    if _backend(ctx, args.backend) == "smolvm":
        return _run_smolvm(ctx, args)
    return _run_container(ctx, args)


def cmd_ls(ctx, args):
    requested = args.backend
    if requested in (None, "auto"):
        shown = False
        if _smolvm_available(ctx):
            result = _smolvm(ctx, ["machine", "ls"], capture=True, check=False)
            rows = [line for line in (result.stdout or "").splitlines()[1:]
                    if line.split() and line.split()[0].startswith(_prefix(ctx))]
            if rows:
                ctx.ui.head("smolvm")
                for line in rows:
                    ctx.ui.say(line)
                shown = True
        try:
            runtime = _container_runtime(ctx)
        except ZixError:
            runtime = None
        if runtime:
            lines = _container_rows(ctx, runtime, args.all)
            if lines:
                ctx.ui.head("container")
                for line in lines:
                    ctx.ui.say("  " + line)
                shown = True
        if not shown:
            ctx.ui.say("no sandboxes")
        return 0
    if requested == "smolvm":
        return _ls_smolvm(ctx, args)
    runtime = _container_runtime(ctx)
    lines = _container_rows(ctx, runtime, args.all)
    if not lines:
        ctx.ui.say("no sandboxes")
        return 0
    for line in lines:
        ctx.ui.say("  " + line)
    return 0


def _container_rows(ctx, runtime, all_containers):
    argv = [runtime, "ps", "--format",
            "{{.ID}}\t{{.Names}}\t{{.Image}}\t{{.Status}}"]
    if all_containers:
        argv.append("-a")
    argv += ["--filter", "name=%s" % _prefix(ctx)]
    result = ctx.runner.run(argv, cwd=ctx.cfg.repo, capture=True, check=False)
    return [l for l in (result.stdout or "").splitlines() if l.strip()]


def cmd_exec(ctx, args):
    if _backend_for(ctx, args, args.name) == "smolvm":
        return _exec_smolvm(ctx, args)
    runtime = _container_runtime(ctx)
    name = args.name or _latest_container(ctx, runtime)
    if not name:
        raise ZixError("no running zix sandbox found (start one with "
                       "`zix sandbox run`)")
    command = list(args.cmds) or ["bash"]
    ctx.runner.run([runtime, "exec", "-it", name] + command,
                   cwd=ctx.cfg.repo, mutating=True)
    return 0


def _latest_container(ctx, runtime):
    result = ctx.runner.run(
        [runtime, "ps", "-q", "--filter", "name=%s" % _prefix(ctx), "-n", "1"],
        cwd=ctx.cfg.repo, capture=True, check=False)
    lines = [l.strip() for l in (result.stdout or "").splitlines() if l.strip()]
    return lines[0] if lines else None


def cmd_rm(ctx, args):
    if args.backend in (None, "auto") and args.all:
        # --all means every sandbox, whichever backend holds it.
        if _smolvm_available(ctx):
            _rm_smolvm(ctx, args)
        return _rm_container(ctx, args)
    if _backend_for(ctx, args, args.name) == "smolvm":
        return _rm_smolvm(ctx, args)
    return _rm_container(ctx, args)


def _rm_container(ctx, args):
    runtime = _container_runtime(ctx)
    if args.all:
        result = ctx.runner.run(
            [runtime, "ps", "-aq", "--filter", "name=%s" % _prefix(ctx)],
            cwd=ctx.cfg.repo, capture=True, check=False)
        ids = [l.strip() for l in (result.stdout or "").splitlines() if l.strip()]
        if not ids:
            ctx.ui.say("no container sandboxes to remove")
            return 0
        argv = [runtime, "rm", "-f"] + ids
    elif args.name:
        argv = [runtime, "rm", "-f", args.name]
    else:
        raise ZixError("give a sandbox name or --all")
    ctx.runner.run(argv, cwd=ctx.cfg.repo, mutating=True)
    return 0


def cmd_branch(ctx, args):
    return _branch_smolvm(ctx, args)


def cmd_checkpoint(ctx, args):
    return _checkpoint_smolvm(ctx, args)


def cmd_resume(ctx, args):
    return _resume_smolvm(ctx, args)
