.text
.align 2
.globl start
start:
    ldr r0, [sp]
    add r1, sp, #4
    add r2, r1, r0, lsl #2
    add r2, r2, #4
    mov r3, r2
Lmc_env_loop:
    ldr r12, [r3], #4
    cmp r12, #0
    bne Lmc_env_loop
    bl _main
    b _exit
