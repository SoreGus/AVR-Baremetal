// core/Helpers.c
// NO AVR-LibC headers.

#include "core/Core.h"

void write_u16(volatile u8* low_addr, u16 value) {
    // AVR 16-bit register write: low byte first, then high byte.
    low_addr[0] = (u8)(value & 0xFF);
    low_addr[1] = (u8)((value >> 8) & 0xFF);
}

void enable_global_interrupts(void) {
    // Equivalent to 'sei'
    __asm__ __volatile__("sei");
}

u8 irq_save_disable(void) {
    // Save SREG and disable interrupts (cli)
    u8 s = SREG;
    __asm__ __volatile__("cli");
    return s;
}

void irq_restore(u8 sreg_saved) {
    // Restore SREG (restores I-bit state)
    SREG = sreg_saved;
}

void cpu_sleep_idle(void) {
    // Enable sleep, Idle mode (SM bits = 0)
    SMCR |= (u8)(1 << SE_BIT);

    // Go to sleep until an interrupt occurs
    __asm__ __volatile__("sleep");

    // Disable sleep right after wake (explicit behavior)
    SMCR &= (u8)~(1 << SE_BIT);
}