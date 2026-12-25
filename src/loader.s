; SNAKE.SYSTEM - ProDOS loader for Snake Byte 2018, ca65 syntax
; Loads SNAKEBYTE at $4000, then LEVELS at $9000, and jumps to $4000.

        .setcpu "6502"
        .org    $2000

MLI     = $BF00
BASIC   = $E000

.macro  hasc    s
        .repeat .strlen(s),i
        .byte   .strat(s,i)|$80
        .endrepeat
.endmacro

        JSR     MLI
        .byte   $C7                     ; GET_PREFIX
        .word   prefix_parms
        JSR     MLI
        .byte   $C6                     ; SET_PREFIX
        .word   prefix_parms
        JSR     load_file               ; SNAKEBYTE at $4000
        BCC     load_levels
        JMP     BASIC
load_levels:
        LDA     #<levels_name           ; now LEVELS at $9000
        STA     open_path
        LDA     #>levels_name
        STA     open_path+1
        LDA     #$90
        STA     read_buffer+1
        LDA     #$20
        STA     read_length+1
        JSR     load_file
        JMP     $4000

; Open, read and close one file. Carry set on error.
load_file:
        JSR     MLI
        .byte   $C8                     ; OPEN
        .word   open_parms
        BCS     load_close
        LDA     open_ref
        STA     read_ref
        STA     close_ref
        JSR     MLI
        .byte   $CA                     ; READ
        .word   read_parms
load_close:
        PHP                             ; keep the error flag
        JSR     MLI
        .byte   $CC                     ; CLOSE
        .word   close_parms
        PLP
        RTS

prefix_parms:   .byte   1
                .word   $0280
open_parms:     .byte   3
open_path:      .word   game_name
                .word   $B000           ; I/O buffer
open_ref:       .byte   0
read_parms:     .byte   4
read_ref:       .byte   0
read_buffer:    .word   $4000
read_length:    .word   $6000
                .word   0               ; bytes actually read
close_parms:    .byte   1
close_ref:      .byte   0
game_name:      .byte   9,"SNAKEBYTE"
levels_name:    .byte   6,"LEVELS"

        .byte   $8D
        hasc    "Antoine Vignau & Olivier Zardini"
        .byte   $8D
        hasc    "Brutal Deluxe Software, Jul/2018"
        .byte   $8D
        .res    $2100-*,0
