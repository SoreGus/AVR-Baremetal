// core/Timer.c
// Timer1 configuration for 1ms tick using Compare Match A interrupt.
// ISR lives here (hardware responsibility).
// NO AVR-LibC headers.

#include "core/Core.h"

// Global millisecond counter updated by the Timer1 ISR
volatile u32 g_ms = 0;

// Tick counter: incremented by ISR, decremented by main via tick_take().
volatile u8 g_tick_count = 0;

// -----------------------------
// ISR (Timer1 Compare Match A)
// -----------------------------
void TIMER1_COMPA_VECTOR(void) __attribute__((signal, used, externally_visible));
void TIMER1_COMPA_VECTOR(void) {
    g_ms++;

    // Saturating tick counter (prevents overflow if main is stalled)
    if (g_tick_count != 0xFF) {
        g_tick_count++;
    }
}

void timer1_init_1ms_interrupt(void) {
    // Goal: 1 ms interrupt using Timer1 in CTC mode.
    // F_CPU = 16,000,000 Hz
    // Prescaler = 64 => 250,000 Hz
    // 1 ms => 250 ticks => OCR1A = 249

    // Disable Timer1 Compare Match A interrupt during configuration
    TIMSK1 &= (u8)~(1 << OCIE1A_BIT);

    // Stop timer while configuring (clear prescaler bits)
    TCCR1B &= (u8)~((1 << CS12_BIT) | (1 << CS11_BIT) | (1 << CS10_BIT));

    // Clear CTC bit (we will set it explicitly later)
    TCCR1B &= (u8)~(1 << WGM12_BIT);

    // Normal port operation; also clears WGM10/WGM11 in TCCR1A
    TCCR1A = 0;
    TCCR1C = 0;

    // Reset counter
    write_u16((volatile u8*)TCNT1L_ADDR, 0);

    // Set TOP for 1ms
    write_u16((volatile u8*)OCR1AL_ADDR, 249);

    // Clear pending compare match flag (write 1 to clear)
    TIFR1 |= (u8)(1 << OCF1A_BIT);

    // CTC mode (WGM12=1)
    TCCR1B |= (u8)(1 << WGM12_BIT);

    // Ensure counter starts from 0
    write_u16((volatile u8*)TCNT1L_ADDR, 0);

    // Enable Timer1 Compare Match A interrupt
    TIMSK1 |= (u8)(1 << OCIE1A_BIT);

    // Start timer: prescaler = 64 (CS11=1, CS10=1)
    TCCR1B |= (u8)((1 << CS11_BIT) | (1 << CS10_BIT));
}

u8 tick_take(void) {
    // Atomically consume one pending tick.
    u8 s = irq_save_disable();
    u8 had = (g_tick_count != 0);
    if (had) {
        g_tick_count--;
    }
    irq_restore(s);
    return had;
}