// core/Core.h
// Project core definitions (types, MCU selection, bit positions, and public APIs).
// NO AVR-LibC headers.

#pragma once

// -----------------------------
// Basic types
// -----------------------------
typedef unsigned char  u8;
typedef unsigned short u16;
typedef unsigned long  u32;

// -----------------------------
// MCU selection (compile-time)
// -----------------------------
#if defined(BOARD_UNO) && defined(BOARD_LEONARDO)
#error "Define only one: BOARD_UNO or BOARD_LEONARDO"
#endif

#if !defined(BOARD_UNO) && !defined(BOARD_LEONARDO)
#error "No board selected. Compile with -D BOARD_UNO or -D BOARD_LEONARDO"
#endif

// Anchor header (kept minimal on purpose)
#include "avr/ATmega_select.h"

#if defined(BOARD_UNO)
#include "avr/ATmega328P.h"
#elif defined(BOARD_LEONARDO)
#include "avr/ATmega32U4.h"
#endif

// -----------------------------
// Bit positions (generic)
// -----------------------------

// Timer1 CTC setup
#define WGM12_BIT 3
#define CS10_BIT  0
#define CS11_BIT  1
#define CS12_BIT  2

// TIMSK1 bits
#define OCIE1A_BIT 1

// TIFR1 bits
#define OCF1A_BIT  1

// SMCR bits
#define SE_BIT     0
// SM[2:0] = 000 => Idle sleep mode (default)

// -----------------------------
// Shared globals
// -----------------------------
extern volatile u32 g_ms;

// Pending timer ticks (counter). Incremented in Timer ISR, consumed in main.
extern volatile u8 g_tick_count;

// Atomically consume ONE pending tick (returns 1 if a tick was consumed, else 0).
u8 tick_take(void);

// -----------------------------
// Public APIs
// -----------------------------

// helpers
void write_u16(volatile u8* low_addr, u16 value);
void enable_global_interrupts(void);
u8   irq_save_disable(void);
void irq_restore(u8 sreg_saved);
void cpu_sleep_idle(void);

// timer
void timer1_init_1ms_interrupt(void);

// scheduler
typedef void (*task_fn)(void);
void schedule_ms(u32 interval_ms, task_fn cb);
void scheduler_run(void);