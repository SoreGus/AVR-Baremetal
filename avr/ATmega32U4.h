// avr/ATmega32U4.h
// ATmega32U4 register map + board bindings (Arduino Leonardo / 32U4 boards).
// NO AVR-libc headers.

#pragma once

// -----------------------------
// Built-in LED (official Leonardo): PC7 (D13 / LED_BUILTIN)
// Many 32U4 clones: PB7
// We'll support a fallback.
// -----------------------------
#define LED_BIT 7

// Port B
#define DDRB_ADDR   0x24
#define PORTB_ADDR  0x25
#define DDRB   (*(volatile u8*)DDRB_ADDR)
#define PORTB  (*(volatile u8*)PORTB_ADDR)

// Port C (Leonardo LED on PC7)
#define DDRC_ADDR   0x27
#define PORTC_ADDR  0x28
#define DDRC   (*(volatile u8*)DDRC_ADDR)
#define PORTC  (*(volatile u8*)PORTC_ADDR)

// Primary LED port (Leonardo): PORTC bit 7
#define LED_DDR_PRIMARY  DDRC
#define LED_PORT_PRIMARY PORTC

// Optional fallback for common clones: PORTB bit 7
#define LED_HAS_FALLBACK 1
#define LED_DDR_FALLBACK  DDRB
#define LED_PORT_FALLBACK PORTB
#define LED_FALLBACK_BIT  7

// -----------------------------
// Core registers
// -----------------------------
#define SREG_ADDR   0x5F
#define SREG (*(volatile u8*)SREG_ADDR)

// -----------------------------
// Timer1 registers (ATmega32U4)
// (These addresses match avr-libc iom32u4 / device packs.)
// -----------------------------
#define TCCR1A_ADDR 0x80
#define TCCR1B_ADDR 0x81
#define TCCR1C_ADDR 0x82
#define TCNT1L_ADDR 0x84
#define TCNT1H_ADDR 0x85
#define OCR1AL_ADDR 0x88
#define OCR1AH_ADDR 0x89

#define TCCR1A (*(volatile u8*)TCCR1A_ADDR)
#define TCCR1B (*(volatile u8*)TCCR1B_ADDR)
#define TCCR1C (*(volatile u8*)TCCR1C_ADDR)
#define TCNT1L (*(volatile u8*)TCNT1L_ADDR)
#define TCNT1H (*(volatile u8*)TCNT1H_ADDR)
#define OCR1AL (*(volatile u8*)OCR1AL_ADDR)
#define OCR1AH (*(volatile u8*)OCR1AH_ADDR)

#define TIMSK1_ADDR 0x6F
#define TIMSK1 (*(volatile u8*)TIMSK1_ADDR)

#define TIFR1_ADDR  0x36
#define TIFR1  (*(volatile u8*)TIFR1_ADDR)

// -----------------------------
// Sleep control
// -----------------------------
#define SMCR_ADDR 0x53
#define SMCR (*(volatile u8*)SMCR_ADDR)

// -----------------------------
// ISR vector symbol (Timer1 COMPA)
// ATmega32U4: TIMER1_COMPA_vect => __vector_17
// -----------------------------
#define TIMER1_COMPA_VECTOR __vector_17