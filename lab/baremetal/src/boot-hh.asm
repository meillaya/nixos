; Higher-half MBR: load a 32-bit stage2 at 0x8000 and the flat kernel at
; 0x10000, enter protected mode with a flat GDT, and jump to stage2. Stage2
; builds the page tables and finishes the jump above 3 GiB.

BITS 16
ORG 0x7C00

COM1         equ 0x3F8
STAGE2_SEG   equ 0x0800          ; physical 0x8000
STAGE2_LBA   equ 1
STAGE2_COUNT equ 8               ; 4 KiB, the paging stub is tiny
KERNEL_SEG   equ 0x1000          ; physical 0x10000
KERNEL_LBA   equ 9
KERNEL_COUNT equ 128             ; 64 KiB
DEBUG_EXIT   equ 0x501

start:
    cli
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0x7C00
    mov [boot_drive], dl

    call serial_init
    mov si, msg_boot
    call serial_print

    mov ah, 0x41
    mov bx, 0x55AA
    mov dl, [boot_drive]
    int 0x13
    jc .disk_error
    cmp bx, 0xAA55
    jne .disk_error

    mov si, dap_stage2
    mov ah, 0x42
    mov dl, [boot_drive]
    int 0x13
    jc .disk_error

    mov si, dap_kernel
    mov ah, 0x42
    mov dl, [boot_drive]
    int 0x13
    jc .disk_error

    mov si, msg_loaded
    call serial_print

    in al, 0x92
    or al, 2
    and al, 0xFE
    out 0x92, al

    cli
    lgdt [gdt_desc]
    mov eax, cr0
    or eax, 1
    mov cr0, eax
    jmp dword 0x08:pm_entry

.disk_error:
    mov si, msg_error
    call serial_print
    mov dx, DEBUG_EXIT
    mov eax, 32
    out dx, eax
.halt:
    cli
    hlt
    jmp .halt

serial_init:
    mov dx, COM1 + 1
    xor al, al
    out dx, al
    mov dx, COM1 + 3
    mov al, 0x80
    out dx, al
    mov dx, COM1
    mov al, 3
    out dx, al
    mov dx, COM1 + 1
    xor al, al
    out dx, al
    mov dx, COM1 + 3
    mov al, 3
    out dx, al
    mov dx, COM1 + 2
    mov al, 0xC7
    out dx, al
    mov dx, COM1 + 4
    mov al, 0x0B
    out dx, al
    ret

serial_print:
    lodsb
    test al, al
    jz .done
    mov bl, al
.wait_tx:
    mov dx, COM1 + 5
    in al, dx
    test al, 0x20
    jz .wait_tx
    mov dx, COM1
    mov al, bl
    out dx, al
    jmp serial_print
.done:
    ret

BITS 32
pm_entry:
    mov ax, 0x10
    mov ds, ax
    mov es, ax
    mov fs, ax
    mov gs, ax
    mov ss, ax
    mov esp, 0x90000
    mov eax, STAGE2_SEG << 4
    jmp eax

boot_drive: db 0

msg_boot:   db 'bmlab-hh: MBR loading stage2 and kernel', 13, 10, 0
msg_loaded: db 'bmlab-hh: loaded, entering protected mode', 13, 10, 0
msg_error:  db 'bmlab-hh: disk read failed', 13, 10, 0

align 4
dap_stage2:
    db 0x10, 0
    dw STAGE2_COUNT
    dw 0x0000
    dw STAGE2_SEG
    dq STAGE2_LBA

dap_kernel:
    db 0x10, 0
    dw KERNEL_COUNT
    dw 0x0000
    dw KERNEL_SEG
    dq KERNEL_LBA

align 8
gdt:
    dq 0
    dq 0x00CF9A000000FFFF
    dq 0x00CF92000000FFFF
gdt_end:
gdt_desc:
    dw gdt_end - gdt - 1
    dd gdt

times 510 - ($ - $$) db 0
dw 0xAA55
