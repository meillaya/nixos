// Rust port of the UEFI demo. No std, no allocator: core, inline asm for the
// serial port and the QEMU debug exit, and the same harness as every other
// boot path.
//
// Built for x86_64-unknown-uefi, which produces the PE/COFF the firmware
// loads. core comes from the rust-std component for that target.

#![no_std]
#![no_main]

use core::panic::PanicInfo;

const COM1: u16 = 0x3F8;
const DEBUG_EXIT_PORT: u16 = 0x501;

#[inline(always)]
unsafe fn outb(port: u16, value: u8) {
    core::arch::asm!("out dx, al", in("dx") port, in("al") value);
}

#[inline(always)]
unsafe fn outl(port: u16, value: u32) {
    core::arch::asm!("out dx, eax", in("dx") port, in("eax") value);
}

#[inline(always)]
unsafe fn inb(port: u16) -> u8 {
    let value: u8;
    core::arch::asm!("in al, dx", in("dx") port, out("al") value);
    value
}

fn serial_init() {
    unsafe {
        outb(COM1 + 1, 0x00);
        outb(COM1 + 3, 0x80);
        outb(COM1 + 0, 0x03);
        outb(COM1 + 1, 0x00);
        outb(COM1 + 3, 0x03);
        outb(COM1 + 2, 0xC7);
        outb(COM1 + 4, 0x0B);
    }
}

fn serial_putc(byte: u8) {
    unsafe {
        while inb(COM1 + 5) & 0x20 == 0 {}
        outb(COM1, byte);
    }
}

fn serial_puts(text: &str) {
    for byte in text.bytes() {
        if byte == b'\n' {
            serial_putc(b'\r');
        }
        serial_putc(byte);
    }
}

#[panic_handler]
fn panic(_info: &PanicInfo) -> ! {
    loop {
        core::hint::spin_loop();
    }
}

#[no_mangle]
pub extern "efiapi" fn efi_main(
    _image_handle: *mut core::ffi::c_void,
    _system_table: *mut core::ffi::c_void,
) -> ! {
    serial_init();
    serial_puts("bmlab-rust: firmware loaded the Rust PE/COFF app\n");
    serial_puts("bmlab-rust: hello from Rust under UEFI\n");
    unsafe {
        outl(DEBUG_EXIT_PORT, 16);
    }
    loop {
        core::hint::spin_loop();
    }
}
