; Stage2 for long mode: build PML4 and PDPT with one 1 GiB page, turn on PAE,
; LME and paging, then far-jump to a 64-bit code segment and call the kernel
; loaded at 0x10000.
;
; A single 1 GiB page keeps the walk to two tables. It needs the CPU's 1 GiB
; page support (PDPE1GB), which every x86_64 CPU QEMU models has.

BITS 32
ORG 0x8000

; Serial markers, so a failure points at the step that caused it. EAX and EDX
; are preserved: EAX is the value about to be written to CR0.
%macro mark 1
%if __BITS__ = 64
    push rax
    push rdx
%else
    push eax
    push edx
%endif
    mov dx, 0x3F8
    mov al, %1
    out dx, al
%if __BITS__ = 64
    pop rdx
    pop rax
%else
    pop edx
    pop eax
%endif
%endmacro

_start:
    cld

    ; PML4 at 0x1000, PDPT at 0x2000. Zero both.
    mov edi, 0x1000
    xor eax, eax
    mov ecx, 2048
    rep stosd

    ; PML4[0] -> PDPT at 0x2000.
    mov dword [0x1000], 0x2003

    ; PDPT[0]: 1 GiB page, physical 0, present and writable.
    mov dword [0x2000], 0x83

    ; PAE first, then CR3: the PDPT pointer is only loaded by a CR3 write made
    ; after CR4.PAE is set.
    mov eax, cr4
    or eax, 0x20
    mov cr4, eax

    mov eax, 0x1000
    mov cr3, eax

    ; EFER.LME.
    mov ecx, 0xC0000080
    rdmsr
    or eax, 0x100
    wrmsr

    ; CR0.PG | PE.
    mov eax, cr0
    or eax, 0x80000001
    mark 'A'
    mov cr0, eax
    mark 'B'

    lgdt [gdt_desc]
    mark 'C'
    jmp dword 0x08:long_entry

BITS 64
long_entry:
    mark 'D'
    mov ax, 0x10
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov fs, ax
    mov gs, ax

    mov rsp, 0x90000
    mov rax, 0x10000
    mark 'E'
    call rax

.halt:
    cli
    hlt
    jmp .halt

align 8
gdt:
    dq 0
    dq 0x00AF9A000000FFFF        ; 64-bit code
    dq 0x00CF92000000FFFF        ; data
gdt_end:
gdt_desc:
    dw gdt_end - gdt - 1
    dd gdt
