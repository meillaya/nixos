; 512-byte MBR boot sector. The BIOS loads it at 0x7C00 in 16-bit real mode,
; so this is the same path a USB stick takes. Serial output plus the same
; isa-debug-exit status the C kernel uses keep the harness identical.

BITS 16
ORG 0x7C00

COM1       equ 0x3F8
DEBUG_EXIT equ 0x501

start:
    cli
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0x7C00

    ; COM1: 38400 8N1, FIFO on, DTR/RTS/OUT2.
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

    mov si, banner
.print:
    lodsb
    test al, al
    jz .exit
    mov bl, al
.wait:
    mov dx, COM1 + 5
    in al, dx
    test al, 0x20
    jz .wait
    mov dx, COM1
    mov al, bl
    out dx, al
    jmp .print

.exit:
    mov dx, DEBUG_EXIT
    mov eax, 16
    out dx, eax
.halt:
    cli
    hlt
    jmp .halt

banner: db 'bmlab-sector: hello from real mode', 13, 10, 0

times 510 - ($ - $$) db 0
dw 0xAA55
