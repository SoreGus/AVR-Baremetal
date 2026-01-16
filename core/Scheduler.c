// core/Scheduler.c
// Simple cooperative scheduler driven by g_ms (updated in Timer ISR).
// Runs callbacks in main context (NOT inside ISR).
// NO AVR-LibC headers.

#include "core/Core.h"

typedef struct {
    u32 interval_ms;
    u32 next_run_ms;
    task_fn callback;
} scheduled_task_t;

#ifndef MAX_TASKS
#define MAX_TASKS 4
#endif

static scheduled_task_t g_tasks[MAX_TASKS];
static u8 g_task_count = 0;

static u32 ms_now_atomic(void) {
    // Atomic snapshot of time (g_ms is 32-bit on an 8-bit MCU)
    u8 s = irq_save_disable();
    u32 now = g_ms;
    irq_restore(s);
    return now;
}

void schedule_ms(u32 interval_ms, task_fn cb) {
    if (interval_ms == 0 || cb == 0) {
        return;
    }

    // Protect against concurrent access (schedule_ms may be called after interrupts are enabled)
    u8 s = irq_save_disable();

    if (g_task_count >= MAX_TASKS) {
        irq_restore(s);
        return;
    }

    u32 now = g_ms; // safe while interrupts are disabled

    scheduled_task_t* t = &g_tasks[g_task_count];
    t->interval_ms = interval_ms;
    t->next_run_ms = now + interval_ms;
    t->callback = cb;
    g_task_count++;

    irq_restore(s);
}

void scheduler_run(void) {
    if (g_task_count == 0) {
        return;
    }

    const u32 now = ms_now_atomic();

    for (u8 i = 0; i < g_task_count; i++) {
        scheduled_task_t* t = &g_tasks[i];

        // If the task is due (or overdue), advance the schedule to the next future slot.
        // We call the callback at most once per scheduler_run() to avoid callback storms
        // if the CPU was busy for a while.
        if (now >= t->next_run_ms) {
            do {
                t->next_run_ms += t->interval_ms;
            } while (now >= t->next_run_ms);

            t->callback();
        }
    }
}