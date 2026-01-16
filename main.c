#include "core/Core.h"

// main.c - Bare-metal blink for Arduino-class AVRs (UNO / LEONARDO)
// NO AVR-LibC headers. Pure register addresses + bit ops.
//
// Timer1 Compare Match A interrupt (ISR) creates a 1ms tick (in core/Timer.c).
// Scheduler runs in main context (core/Scheduler.c).
// Main loop sleeps between interrupts.

static void led_toggle_task(void) {
    LED_PORT_PRIMARY ^= (u8)(1 << LED_BIT);

#if defined(LED_HAS_FALLBACK)
    LED_PORT_FALLBACK ^= (u8)(1 << LED_FALLBACK_BIT);
#endif
}

int main(void) {
    // Configure LED pin(s) as output
    LED_DDR_PRIMARY |= (u8)(1 << LED_BIT);
    LED_PORT_PRIMARY &= (u8)~(1 << LED_BIT);

#if defined(LED_HAS_FALLBACK)
    LED_DDR_FALLBACK |= (u8)(1 << LED_FALLBACK_BIT);
    LED_PORT_FALLBACK &= (u8)~(1 << LED_FALLBACK_BIT);
#endif

    // Setup Timer1 1ms ISR
    timer1_init_1ms_interrupt();

    // Enable global interrupts
    enable_global_interrupts();

    schedule_ms(300, led_toggle_task);

    while (1) {
        // Sleep until an interrupt occurs (Timer1 wakes us every ~1ms)
        cpu_sleep_idle();

        // Run due tasks only when a timer tick occurred.
        // If the tick mechanism becomes counter-based later, this will drain all pending ticks.
        while (tick_take()) {
            scheduler_run();
        }
    }

    return 0;
}