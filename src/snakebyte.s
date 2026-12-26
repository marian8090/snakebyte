; Snake Byte 2018 (ProDOS) - reconstructed 6502 source, ca65 syntax
;
; Original game (c) 1982 Chuck Sommerville / Sirius Software
; ProDOS version 2018 Brutal Deluxe Software
;
; Disassembled from the SNAKEBYTE file. Labels and comments are a
; reconstruction, not the author's own.

        .setcpu "6502"
        .org    $4000

; high-ASCII string, no terminator
.macro  hasc    s
        .repeat .strlen(s),i
        .byte   .strat(s,i)|$80
        .endrepeat
.endmacro

; zero page
shape       = $00           ; shape number for draw_cell / PRINT scratch
color       = $01           ; hi-res color-pattern number
cellx       = $02           ; cell column 0-39
celly       = $03           ; cell row 0-39
hptr        = $04           ; hi-res screen pointer (2 bytes)
patidx      = $06           ; index into color_patterns
line        = $07           ; scan line within cell 0-3
lineend     = $08           ; last column/row of a line being drawn
lvlptr      = $0A           ; level data read pointer (2 bytes)
strptr      = $0C           ; inline string pointer (2 bytes)
rndptr      = $0E           ; pointer into random_table (2 bytes)
WNDTOP      = $22           ; Monitor: text window top
CH          = $24           ; Monitor: cursor column
CV          = $25           ; Monitor: cursor row
BASL        = $28           ; Monitor: text line base
BASH        = $29
H2          = $2C           ; Monitor: HLINE right end; also "digit printed" flag
CSWL        = $36           ; Monitor: character output vector
CSWH        = $37

speed       = $0300         ; delay count per move; lower is faster (starts $52)
num_plums   = $0301         ; plums chosen by player, 0-4
demo_flag   = $0302         ; nonzero = self-running demo
level_index = $0303         ; level to look up in level data (binary, 1-based)
level_time  = $0304         ; (T)empo value from level data
belly_flag  = $0305         ; next body segment is drawn with an apple in it
SOFTEV      = $03F2         ; reset vector
PWREDUP     = $03F4         ; reset vector check byte
MLI         = $BF00         ; ProDOS entry point
KBD         = $C000
KBDSTRB     = $C010
CYAREG      = $C036         ; IIgs speed register
TXTCLR      = $C050         ; graphics
MIXCLR      = $C052         ; full screen
MIXSET      = $C053         ; 4 text lines
TXTPAGE1    = $C054
TXTPAGE2    = $C055
LORES       = $C056         ; LORES,X: X=0 lo-res, X=1 hi-res
HIRES       = $C057
CLRAN1      = $C05A         ; joyport select
SETAN1      = $C05B         ; joyport select
PB0         = $C061
PB1         = $C062
PB2         = $C063
BASIC       = $E000
PLOT        = $F800         ; lo-res plot at Y,A
HLINE       = $F819         ; lo-res horizontal line
SETCOL      = $F864         ; set lo-res color
SCRN        = $F871         ; read lo-res color at Y,A
HOME        = $FC58
VTABCV      = $FC68         ; tail of LF: move to row CV
COUT        = $FDED
COUT1       = $FDF0
IDROUTINE   = $FE1F         ; carry clear on a IIgs

; The title picture, shown on hi-res page 2. Its first three bytes are
; overwritten by a jump to the program entry, because the loader runs $4000.
title_image:
        JMP     start
        .incbin "title.bin",3

; Hi-res address of each cell row, low bytes.
hgr_row_lo:
        .byte   $00,$00,$80,$80,$00,$00,$80,$80,$00,$00,$80,$80,$00,$00,$80,$80
        .byte   $28,$28,$A8,$A8,$28,$28,$A8,$A8,$28,$28,$A8,$A8,$28,$28,$A8,$A8
        .byte   $50,$50,$D0,$D0,$50,$50,$D0,$D0,$50,$50,$D0,$D0,$50,$50,$D0,$D0

; High bytes.
hgr_row_hi:
        .byte   $20,$30,$20,$30,$21,$31,$21,$31,$22,$32,$22,$32,$23,$33,$23,$33
        .byte   $20,$30,$20,$30,$21,$31,$21,$31,$22,$32,$22,$32,$23,$33,$23,$33
        .byte   $20,$30,$20,$30,$21,$31,$21,$31,$22,$32,$22,$32,$23,$33,$23,$33

; Current shape, 4 scan lines.
shape_buf:
        .byte   $FF,$FF,$FF,$FF

; 16 colors x 8 bytes, indexed color*8 + (line&1)*4 + (cellx&3).
color_patterns:
        .byte   $00,$00,$00,$00,$00,$00,$00,$00; color 0
        .byte   $88,$91,$A2,$C4,$A2,$C4,$88,$91; color 1
        .byte   $C4,$88,$91,$A2,$91,$A2,$C4,$88; color 2
        .byte   $55,$2A,$55,$2A,$55,$2A,$55,$2A; color 3
        .byte   $08,$11,$22,$44,$22,$44,$08,$11; color 4
        .byte   $2A,$55,$2A,$55,$55,$2A,$55,$2A; color 5
        .byte   $D5,$AA,$D5,$AA,$D5,$AA,$D5,$AA; color 6
        .byte   $F7,$EE,$DD,$BB,$DD,$BB,$F7,$EE; color 7
        .byte   $11,$22,$44,$08,$44,$08,$11,$22; color 8
        .byte   $AA,$D5,$AA,$D5,$AA,$D5,$AA,$D5; color 9
        .byte   $33,$66,$4C,$19,$4C,$19,$33,$66; color 10
        .byte   $AA,$D5,$AA,$D5,$55,$2A,$55,$2A; color 11
        .byte   $2A,$55,$2A,$55,$2A,$55,$2A,$55; color 12
        .byte   $AA,$D5,$AA,$D5,$2A,$55,$2A,$55; color 13
        .byte   $3B,$77,$6E,$5D,$6E,$5D,$3B,$77; color 14
        .byte   $7F,$7F,$7F,$7F,$7F,$7F,$7F,$7F; color 15

; Draw hi-res cell: shape at cellx,celly in color. The lo-res page is the
; real playfield; hi-res is a parallel picture of it.
draw_cell:
        JSR     load_shape

; As draw_cell, but shape_buf is already filled.
draw_cell_preloaded:
        LDX     #$00
        LDY     celly
        STX     line
        LDA     hgr_row_lo,Y
        STA     hptr
        LDA     hgr_row_hi,Y
        STA     hptr+1
L60F7:
        LDA     color
        STA     patidx
        LDA     line
        ROR     A
        ROL     patidx
        ASL     patidx
        ASL     patidx
        LDA     cellx
        AND     #$03
        ORA     patidx
        STA     patidx
        LDY     patidx
        LDA     color_patterns,Y
        LDY     cellx
        AND     shape_buf,X
        STA     (hptr),Y
        INX
        INC     line
        LDA     hptr+1
        CLC
        ADC     #$04
        STA     hptr+1
        CPX     #$04
        BNE     L60F7                   ; four scan lines per cell
        RTS

; Copy the 4 bytes of shape number `shape` into shape_buf.
load_shape:
        LDA     shape
        ASL     A
        ASL     A
        TAX
        LDA     shapes,X
        STA     shape_buf
        INX
        LDA     shapes,X
        STA     shape_buf+1
        INX
        LDA     shapes,X
        STA     shape_buf+2
        INX
        LDA     shapes,X
        STA     shape_buf+3
        RTS

; Draw a row of cells from cellx to lineend.
draw_hline_hgr:
        JSR     load_shape
L614B:
        JSR     draw_cell_preloaded
        LDA     cellx
        CMP     lineend
        BEQ     L6159
        INC     cellx
        JMP     L614B
L6159:
        RTS

; Draw a column of cells from celly to lineend.
draw_vline_hgr:
        JSR     load_shape
L615D:
        JSR     draw_cell_preloaded
        LDA     celly
        CMP     lineend
        BEQ     L6159
        INC     celly
        JMP     L615D

; Cell shapes, 4 bytes (scan lines) each. A 1 bit lets the color through.
shapes:
        .byte   $00,$00,$00,$00         ; $00 blank
        .byte   $8C,$BF,$8C,$00         ; $01 head right, also the apple
        .byte   $00,$8C,$BF,$8C         ; $02 head up
        .byte   $98,$FE,$98,$00         ; $03 head left
        .byte   $8C,$BF,$8C,$00         ; $04 head down
        .byte   $B3,$B0,$8F,$00         ; $05 left turn while heading right
        .byte   $8F,$B0,$B3,$B3         ; $06
        .byte   $FC,$83,$F3,$B3         ; $07
        .byte   $F3,$83,$FC,$00         ; $08
        .byte   $FF,$00,$FF,$00         ; $09 straight right
        .byte   $B3,$B3,$B3,$B3         ; $0A straight up
        .byte   $FF,$00,$FF,$00         ; $0B straight left
        .byte   $B3,$B3,$B3,$B3         ; $0C straight down
        .byte   $E0,$FF,$E0,$00         ; $0D tail right
        .byte   $BF,$0C,$0C,$0C         ; $0E tail up
        .byte   $83,$FF,$83,$00         ; $0F tail left
        .byte   $0C,$0C,$0C,$BF         ; $10 tail down
        .byte   $8F,$B0,$B3,$B3         ; $11 right turn while heading right
        .byte   $FC,$83,$F3,$B3         ; $12
        .byte   $F3,$83,$FC,$00         ; $13
        .byte   $B3,$B0,$8F,$00         ; $14
        .byte   $FF,$FF,$FF,$FF         ; $15 solid
        .byte   $E0,$F8,$FE,$FF         ; $16 triangle
        .byte   $FF,$BF,$0F,$03         ; $17
        .byte   $03,$0F,$BF,$FF         ; $18
        .byte   $FF,$FE,$F8,$E0         ; $19
        .byte   $9C,$E3,$E3,$9C         ; $1A plum
        .res    41,$00

; Take the next key from the 16-byte type-ahead queue. A=0 if empty.
dequeue_key:
        LDX     key_head
        LDA     key_queue,X
        BPL     L6216
        PHA
        LDA     #$00
        STA     key_queue,X
        INX
        TXA
        AND     #$0F
        STA     key_head
        PLA
L6216:
        RTS

; If a key is waiting, add it to the queue (dropped when full).
poll_keyboard:
        LDX     key_tail
        LDA     KBD
        BPL     L6216
        STA     KBDSTRB
        STA     key_queue,X
        INX
        TXA
        AND     #$0F
        CMP     key_head
        BEQ     L6216
        STA     key_tail
        RTS

; Column step for direction 0-4 (none, right, up, left, down).
dir_dx:
        .byte   $00,$01,$00,$FF,$00

; Row step for each direction.
dir_dy:
        .byte   $00,$00,$FF,$00,$01

key_queue:
        .res    16,$00
key_head:        .byte   $00            ; next key to take
key_tail:        .byte   $00            ; next free slot
head_dir:        .byte   $00            ; 1=right 2=up 3=left 4=down
head_x:          .byte   $00
head_y:          .byte   $00
tail_x:          .byte   $00
tail_y:          .byte   $00
result:          .byte   $00            ; lo-res color hit, or $FE/$FF
grow_count:      .byte   $00            ; moves left before the tail follows
timer:           .byte   $00            ; moves left to eat an apple

; Reset the snake to the bottom gate, heading up, and enter the move loop.
init_snake:
        LDA     #$14
        JSR     init_plums
        STA     tail_x
        LDA     #$27
        STA     head_y
        STA     tail_y
        LDA     #$02
        STA     head_dir                ; heading up
        LDA     #$0A
        STA     grow_count              ; grow by 10
        LDA     #$64                    ; placeholder; replaced from time_limit on later entries
        STA     timer
        LDX     #$0F
        LDA     #$00
L6279:
        STA     key_queue,X
        DEX
        BPL     L6279
        STA     key_head
        STA     key_tail
        JMP     move_loop_entry

; Resume moving after an apple or a timeout. Returns with `result` set:
;   $00 left by the top gate, $0F ate an apple, $FE out of time,
;   $FF player quit (Ctrl-R), anything else = crashed into that color.
move_loop_entry:
        JSR     demo_find_apple

move_loop:
        JSR     poll_keyboard
        JSR     read_input

handle_key:
        BPL     no_turn

turn_right:
        LDX     #$10
        STX     turn_click              ; long click for a turn
        CMP     #$95                    ; right arrow
        BNE     L6306
        LDA     head_dir
        DEC     head_dir                ; clockwise
        CLC
        ADC     #$10                    ; right-turn shapes $11-$14

; A = body shape for the cell the head is leaving.
advance_head:
        STA     shape
        LDA     #$0C
        STA     color
        LDA     head_x                  ; draw the segment being left
        STA     cellx
        LDA     head_y
        STA     celly
        JSR     draw_body
        LDX     head_dir                ; wrap direction to 1-4
        DEX
        TXA
        AND     #$03
        TAX
        INX
        STX     head_dir
        TXA
        JSR     SETCOL                  ; mark old head cell with its direction
        LDY     head_x
        LDA     head_y
        JSR     PLOT
        LDX     head_dir
        LDA     head_x
        CLC
        ADC     dir_dx,X                ; step the head
        STA     head_x
        LDA     head_y
        CLC
        ADC     dir_dy,X
        STA     head_y
        LDY     head_x
        JSR     SCRN                    ; what is in the new cell?
        STA     result
        LDA     head_x
        STA     cellx
        LDA     head_y
        STA     celly
        LDA     head_dir
        STA     shape
        JSR     draw_cell
        JMP     check_hit
L6306:
        BNE     try_turn_left

no_turn:
        LDA     demo_flag
        BEQ     go_straight
        JSR     demo_steer
        BPL     go_straight
        JMP     turn_right

go_straight:
        LDA     head_dir
        CLC
        ADC     #$08                    ; straight shapes $09-$0C
        JMP     advance_head

try_turn_left:
        CMP     #$88                    ; left arrow
        BNE     try_quit
        LDA     head_dir
        INC     head_dir
        CLC
        ADC     #$04                    ; left-turn shapes $05-$08
        JMP     advance_head

; The cell ahead was empty: plot the head and see if it reached the exit.
moved_ok:
        LDA     #$07                    ; head color
        JSR     SETCOL
        LDA     head_y
        LDY     head_x
        JSR     PLOT
        LDA     head_x
        CMP     #$14                    ; column $14, row 0 = the exit
        BNE     move_tail
        LDA     head_y
        BNE     move_tail
        RTS

try_quit:
        CMP     #$92                    ; Ctrl-R
        BNE     try_absolute
        LDA     #$FF
        STA     result
        RTS

; I/J/K/M are absolute directions: turn them into a relative turn using
; the current direction.
try_absolute:
        CMP     #$C9                    ; I
        BNE     L6360
        LDX     head_dir
        LDA     key_i_turn,X
        JMP     handle_key
L6360:
        CMP     #$CA                    ; J
        BNE     L636D
        LDX     head_dir
        LDA     key_j_turn,X
        JMP     handle_key
L636D:
        CMP     #$CB                    ; K
        BNE     L637A
        LDX     head_dir
        LDA     key_k_turn,X
        JMP     handle_key
L637A:
        CMP     #$CD                    ; M
        BNE     other_key
        LDX     head_dir
        LDA     key_m_turn,X
        JMP     handle_key

; Key to use for I (up), by head_dir: $88=left, $95=right, 0=ignore.
key_i_turn:
        .byte   $00,$88,$00,$95,$00

; J (left).
key_j_turn:
        .byte   $00,$00,$88,$00,$95

; K (right).
key_k_turn:
        .byte   $00,$00,$95,$00,$88

; M (down).
key_m_turn:
        .byte   $00,$95,$00,$88,$00

other_key:
        JSR     pause_or_mute
        JMP     tick_timer

; Lo-res color of each body cell is the direction the snake left it in,
; so the tail can follow the head without a segment list.
move_tail:
        LDA     grow_count
        BEQ     L63B1
        DEC     grow_count
        LDX     #$07
        STX     turn_click
        JMP     tick_timer
L63B1:
        LDA     tail_y
        LDY     tail_x
        JSR     SCRN                    ; direction the tail must follow
        PHA
        LDA     #$00                    ; erase the old tail
        JSR     SETCOL
        LDA     tail_y
        LDY     tail_x
        JSR     PLOT
        LDA     #$00
        STA     color
        LDA     tail_y
        STA     celly
        LDA     tail_x
        STA     cellx
        JSR     draw_cell
        PLA
        TAX
        LDA     tail_x
        CLC
        ADC     dir_dx,X
        STA     tail_x
        LDA     tail_y
        CLC
        ADC     dir_dy,X
        STA     tail_y
        LDY     tail_x
        JSR     SCRN
        CLC
        ADC     #$0C                    ; tail shapes $0D-$10
        STA     shape
        LDA     #$0C
        STA     color
        LDA     tail_x
        STA     cellx
        LDA     tail_y
        STA     celly
        JSR     draw_cell
        JMP     tick_timer

tick_timer:
        LDY     speaker_switch
        LDA     KBD,Y
        NOP
        NOP
        DEC     timer
        BNE     L6422
        LDA     #$FE                    ; out of time
        STA     result
        RTS
L6422:
        LDA     #$27
        LDY     #$14
        JSR     draw_timer
        CMP     #$00                    ; still open and the snake is clear of it?
        BNE     L6450
        LDA     #$15                    ; close the bottom gate
        STA     shape
        LDA     #$0D
        STA     color
        LDA     #$27
        STA     celly
        LDA     #$12
        STA     cellx
        LDA     #$16
        STA     lineend
        JSR     draw_hline_hgr
        LDA     #$0D
        JSR     SETCOL
        LDA     #$27
        LDY     #$14
        JSR     PLOT
L6450:
        LDX     speed
L6453:
        JSR     tick_delay
        TXA
        PHA
        JSR     poll_keyboard
        LDA     turn_click
        BEQ     L646B
        LDY     speaker_switch
        LDA     KBD,Y
        NOP
        NOP
        DEC     turn_click
L646B:
        PLA
        TAX
        DEX
        BNE     L6453
        JMP     move_loop
turn_click:      .byte   $00            ; speaker clicks still to make

check_hit:
        LDA     result
        BNE     L647C
        JMP     moved_ok
L647C:
        CMP     #$0F                    ; apple?
        BNE     crash_sound
        LDX     #$20
        STX     turn_click
        LDA     #$07
        JSR     SETCOL
        LDA     head_y
        LDY     head_x
        JSR     swallow_apple
        RTS

; Noise from ROM bytes used as delays.
crash_sound:
        NOP
        NOP
        LDX     #$FF
L6498:
        LDA     BASIC,X
        TAY
L649C:
        DEY
        BNE     L649C
        LDY     speaker_switch
        LDA     KBD,Y
        DEX
        BNE     L6498
        RTS

extra_snake_sound:
        LDX     #$00
L64AB:
        TXA
        TAY
L64AD:
        DEY
        BNE     L64AD
        LDY     speaker_switch
        LDA     KBD,Y
        DEX
        BNE     L64AB
L64B9:
        TXA
        TAY
L64BB:
        DEY
        BNE     L64BB
        LDY     speaker_switch
        LDA     KBD,Y
        INX
        BNE     L64B9
        RTS

; Bounce one plum (plum_x/y, plum_dx/dy) and redraw it.
move_plum:
        LDA     #$00
        STA     flag_tmp
        LDA     plum_y
        BNE     L64D3
        RTS
L64D3:
        CLC
        ADC     plum_dy
        STA     new_y
        LDA     plum_x
        CLC
        ADC     plum_dx
        STA     new_x
        TAY
        LDA     new_y
        JSR     SCRN
        CMP     #$00                    ; is the diagonal cell free?
        BEQ     L654C
        LDY     new_x
        LDA     plum_y
        JSR     SCRN
        CMP     #$00                    ; side blocked: reverse dx
        BEQ     L650D
        LDA     plum_x
        STA     new_x
        LDA     plum_dx
        EOR     #$FE
        STA     plum_dx
        INC     flag_tmp
L650D:
        LDA     new_y
        LDY     plum_x
        JSR     SCRN
        CMP     #$00                    ; top/bottom blocked: reverse dy
        BEQ     L652B
        LDA     plum_y
        STA     new_y
        LDA     plum_dy
        EOR     #$FE
        STA     plum_dy
        INC     flag_tmp
L652B:
        LDA     flag_tmp
        BNE     L654C                   ; corner hit: reverse both
        LDA     plum_x
        STA     new_x
        LDA     plum_y
        STA     new_y
        LDA     plum_dx
        EOR     #$FE
        STA     plum_dx
        LDA     plum_dy
        EOR     #$FE
        STA     plum_dy
L654C:
        LDA     #$00
        STA     color
        JSR     SETCOL
        LDA     plum_x
        STA     cellx
        LDA     plum_y
        STA     celly
        JSR     draw_cell
        LDA     plum_y
        LDY     plum_x
        JSR     PLOT
        LDA     #$1A                    ; plum shape
        STA     shape
        LDA     new_y
        BNE     L6573
        RTS
L6573:
        STA     celly
        STA     plum_y
        LDA     new_x
        STA     cellx
        STA     plum_x
        LDA     #$03
        STA     color                   ; plum lo-res color 3
        JSR     SETCOL
        JSR     draw_cell
        LDA     plum_y
        LDY     plum_x
        JSR     PLOT
        RTS

; Move every active plum, then return the next queued key.
move_plums_get_key:
        LDA     num_plums
        BNE     L659C
        JMP     dequeue_key
L659C:
        LDA     plum1_x
        STA     plum_x
        LDA     plum1_y
        STA     plum_y
        LDA     plum1_dx
        STA     plum_dx
        LDA     plum1_dy
        STA     plum_dy
        JSR     move_plum
        LDA     plum_x
        STA     plum1_x
        LDA     plum_y
        STA     plum1_y
        LDA     plum_dx
        STA     plum1_dx
        LDA     plum_dy
        STA     plum1_dy
        LDA     num_plums
        CMP     #$01
        BNE     L65D9
        JMP     dequeue_key
L65D9:
        LDA     plum2_x
        STA     plum_x
        LDA     plum2_y
        STA     plum_y
        LDA     plum2_dx
        STA     plum_dx
        LDA     plum2_dy
        STA     plum_dy
        JSR     move_plum
        LDA     plum_x
        STA     plum2_x
        LDA     plum_y
        STA     plum2_y
        LDA     plum_dx
        STA     plum2_dx
        LDA     plum_dy
        STA     plum2_dy
        LDA     num_plums
        CMP     #$02
        BNE     L6616
        JMP     dequeue_key
L6616:
        LDA     plum3_x
        STA     plum_x
        LDA     plum3_y
        STA     plum_y
        LDA     plum3_dx
        STA     plum_dx
        LDA     plum3_dy
        STA     plum_dy
        JSR     move_plum
        LDA     plum_x
        STA     plum3_x
        LDA     plum_y
        STA     plum3_y
        LDA     plum_dx
        STA     plum3_dx
        LDA     plum_dy
        STA     plum3_dy
        LDA     num_plums
        CMP     #$03
        BNE     L6653
        JMP     dequeue_key
L6653:
        LDA     plum4_x
        STA     plum_x
        LDA     plum4_y
        STA     plum_y
        LDA     plum4_dx
        STA     plum_dx
        LDA     plum4_dy
        STA     plum_dy
        JSR     move_plum
        LDA     plum_x
        STA     plum4_x
        LDA     plum_y
        STA     plum4_y
        LDA     plum_dx
        STA     plum4_dx
        LDA     plum_dy
        STA     plum4_dy
        JMP     dequeue_key

; A = head column. Puts the plums in the corners. Returns A=$14.
init_plums:
        STA     head_x
        LDA     #$01
        STA     plum1_x
        STA     plum1_y
        STA     plum1_dx
        STA     plum1_dy
        STA     plum3_x
        STA     plum3_dx
        STA     plum2_dy
        STA     plum2_y
        LDA     #$26
        STA     plum2_x
        STA     plum3_y
        STA     plum4_x
        STA     plum4_y
        LDA     #$FF
        STA     plum2_dx
        STA     plum3_dy
        STA     plum4_dx
        STA     plum4_dy
        LDA     #$14
        RTS
plum_x:          .byte   $00            ; plum being moved
plum_y:          .byte   $00
plum_dx:         .byte   $00
plum_dy:         .byte   $00
new_x:           .byte   $00
new_y:           .byte   $00
plum1_x:         .byte   $00
plum1_y:         .byte   $00
plum2_x:         .byte   $00
plum2_y:         .byte   $00
plum3_x:         .byte   $00
plum3_y:         .byte   $00
plum4_x:         .byte   $00
plum4_y:         .byte   $00
plum1_dx:        .byte   $00
plum1_dy:        .byte   $00
plum2_dx:        .byte   $00
plum2_dy:        .byte   $00
plum3_dx:        .byte   $00
plum3_dy:        .byte   $00
plum4_dx:        .byte   $00
plum4_dy:        .byte   $00

; Send COUT through hires_cout so text also appears on the hi-res page.
hook_hires_text:
        LDA     #<hires_cout
        STA     CSWL
        LDA     #>hires_cout
        STA     CSWH
        RTS

; COUT hook: draw the character from `font` on hi-res, then print normally.
hires_cout:
        PHA
        AND     #$7F
        CMP     #$20                    ; control characters go straight through
        BCS     hires_cout_draw

hires_cout_done:
        PLA
        JMP     COUT1

hires_cout_draw:
        STA     lineend
        STX     cellx
        STY     celly
        LDA     #$00
        STA     shape
        STA     color
        LDA     BASH
        SEC
        SBC     #$04                    ; text page row to the matching hi-res row
        CLC
        ADC     #$20
        STA     hptr+1
        LDA     BASL
        CLC
        ADC     CH
        STA     hptr
        LDA     lineend
        SEC
        SBC     #$20
        ASL     A
        ASL     A
        ROL     color
        ASL     A
        ROL     color
        CLC
        ADC     #<font
        STA     shape                   ; font + (char-$20)*8
        LDA     color
        ADC     #>font
        STA     color
        LDX     #$00
L6725:
        TXA
        TAY
        LDA     (shape),Y
        LDY     #$00
        STA     (hptr),Y
        LDA     hptr+1
        CLC
        ADC     #$04
        STA     hptr+1
        INX
        CPX     #$08
        BNE     L6725
        LDX     cellx
        LDY     celly
        JMP     hires_cout_done
        JMP     hires_cout_draw

; 96 characters from space, 8 bytes each; bit 0 is the leftmost pixel.
font:
        .byte   $00,$00,$00,$00,$00,$00,$00,$00; $20
        .byte   $08,$08,$08,$08,$08,$00,$08,$00; $21 !
        .byte   $14,$14,$14,$00,$00,$00,$00,$00; $22 "
        .byte   $28,$94,$7E,$14,$BF,$8A,$0A,$00; $23 #
        .byte   $08,$3C,$0A,$1C,$28,$1E,$08,$00; $24 $
        .byte   $06,$26,$10,$08,$04,$32,$30,$00; $25 %
        .byte   $04,$0A,$0A,$04,$2A,$12,$2C,$00; $26 &
        .byte   $08,$08,$08,$00,$00,$00,$00,$00; $27 '
        .byte   $08,$04,$02,$02,$02,$04,$08,$00; $28 (
        .byte   $08,$10,$20,$20,$20,$10,$08,$00; $29 )
        .byte   $08,$2A,$1C,$08,$1C,$2A,$08,$00; $2A *
        .byte   $00,$08,$08,$3E,$08,$08,$00,$00; $2B +
        .byte   $00,$00,$00,$00,$00,$8C,$88,$84; $2C ,
        .byte   $00,$00,$00,$3E,$00,$00,$00,$00; $2D -
        .byte   $00,$00,$00,$00,$00,$00,$8C,$00; $2E .
        .byte   $00,$20,$10,$08,$04,$02,$00,$00; $2F /
        .byte   $8C,$92,$22,$22,$22,$92,$8C,$00; $30 0
        .byte   $08,$0C,$08,$08,$08,$08,$1C,$00; $31 1
        .byte   $1C,$22,$20,$10,$84,$82,$3E,$00; $32 2
        .byte   $3E,$90,$10,$18,$20,$22,$1C,$00; $33 3
        .byte   $10,$18,$14,$12,$3E,$10,$10,$00; $34 4
        .byte   $3E,$02,$1E,$20,$20,$22,$1C,$00; $35 5
        .byte   $18,$04,$82,$1E,$22,$22,$1C,$00; $36 6
        .byte   $3E,$90,$10,$88,$08,$84,$04,$00; $37 7
        .byte   $1C,$22,$22,$1C,$22,$22,$1C,$00; $38 8
        .byte   $1C,$22,$22,$3C,$90,$10,$0C,$00; $39 9
        .byte   $00,$00,$8C,$00,$00,$8C,$00,$00; $3A :
        .byte   $00,$00,$8C,$00,$00,$8C,$88,$84; $3B ;
        .byte   $10,$08,$04,$02,$04,$08,$10,$00; $3C <
        .byte   $00,$00,$3E,$00,$3E,$00,$00,$00; $3D =
        .byte   $04,$08,$10,$20,$10,$08,$04,$00; $3E >
        .byte   $1C,$22,$90,$88,$08,$00,$08,$00; $3F ?
        .byte   $1C,$22,$2A,$3A,$1A,$02,$3C,$00; $40 @
        .byte   $08,$8C,$14,$92,$3E,$22,$22,$00; $41 A
        .byte   $1E,$22,$22,$1E,$22,$22,$1E,$00; $42 B
        .byte   $1C,$22,$02,$02,$02,$22,$1C,$00; $43 C
        .byte   $1E,$22,$22,$22,$22,$22,$1E,$00; $44 D
        .byte   $3E,$02,$02,$1E,$02,$02,$3E,$00; $45 E
        .byte   $3E,$02,$02,$1E,$02,$02,$02,$00; $46 F
        .byte   $3C,$02,$02,$02,$32,$22,$3C,$00; $47 G
        .byte   $22,$22,$22,$3E,$22,$22,$22,$00; $48 H
        .byte   $1C,$08,$08,$08,$08,$08,$1C,$00; $49 I
        .byte   $20,$20,$20,$20,$20,$22,$1C,$00; $4A J
        .byte   $22,$12,$0A,$06,$0A,$12,$22,$00; $4B K
        .byte   $02,$02,$02,$02,$02,$02,$3E,$00; $4C L
        .byte   $22,$36,$2A,$2A,$22,$22,$22,$00; $4D M
        .byte   $22,$22,$26,$2A,$32,$22,$22,$00; $4E N
        .byte   $1C,$22,$22,$22,$22,$22,$1C,$00; $4F O
        .byte   $1E,$22,$22,$1E,$02,$02,$02,$00; $50 P
        .byte   $1C,$22,$22,$22,$2A,$12,$2C,$00; $51 Q
        .byte   $1E,$22,$22,$1E,$0A,$12,$22,$00; $52 R
        .byte   $1C,$22,$02,$1C,$20,$22,$1C,$00; $53 S
        .byte   $3E,$08,$08,$08,$08,$08,$08,$00; $54 T
        .byte   $22,$22,$22,$22,$22,$22,$1C,$00; $55 U
        .byte   $22,$22,$22,$92,$14,$8C,$08,$00; $56 V
        .byte   $22,$22,$22,$2A,$2A,$36,$22,$00; $57 W
        .byte   $22,$92,$14,$08,$14,$92,$22,$00; $58 X
        .byte   $22,$92,$14,$08,$08,$08,$08,$00; $59 Y
        .byte   $3E,$90,$10,$08,$04,$82,$3E,$00; $5A Z
        .byte   $3E,$06,$06,$06,$06,$06,$3E,$00; $5B [
        .byte   $00,$02,$04,$08,$10,$20,$00,$00; $5C \
        .byte   $3E,$30,$30,$30,$30,$30,$3E,$00; $5D ]
        .byte   $00,$00,$08,$14,$22,$00,$00,$00; $5E ^
        .byte   $00,$00,$00,$00,$00,$00,$00,$7F; $5F _
        .byte   $04,$08,$10,$00,$00,$00,$00,$00; $60 `
        .byte   $00,$00,$1C,$20,$3C,$22,$3C,$00; $61 a
        .byte   $00,$08,$1C,$3E,$08,$08,$08,$08; $62 b
        .byte   $00,$08,$08,$08,$08,$3E,$1C,$08; $63 c
        .byte   $00,$00,$04,$06,$7F,$06,$04,$00; $64 d
        .byte   $00,$00,$10,$30,$7F,$30,$10,$00; $65 e
        .byte   $00,$00,$04,$7E,$01,$7E,$04,$00; $66 f
        .byte   $00,$00,$10,$3F,$40,$3F,$10,$00; $67 g
        .byte   $02,$02,$1E,$22,$22,$22,$22,$00; $68 h
        .byte   $08,$00,$0C,$08,$08,$08,$1C,$00; $69 i
        .byte   $10,$00,$18,$10,$10,$10,$12,$0C; $6A j
        .byte   $02,$02,$22,$12,$0E,$12,$22,$00; $6B k
        .byte   $0C,$08,$08,$08,$08,$08,$1C,$00; $6C l
        .byte   $00,$00,$36,$2A,$2A,$2A,$22,$00; $6D m
        .byte   $00,$00,$1E,$22,$22,$22,$22,$00; $6E n
        .byte   $00,$00,$1C,$22,$22,$22,$1C,$00; $6F o
        .byte   $00,$00,$1E,$22,$22,$1E,$02,$02; $70 p
        .byte   $00,$00,$3C,$22,$22,$3C,$20,$20; $71 q
        .byte   $00,$00,$3A,$06,$02,$02,$02,$00; $72 r
        .byte   $00,$00,$3C,$02,$1C,$20,$1E,$00; $73 s
        .byte   $04,$04,$1E,$04,$04,$24,$18,$00; $74 t
        .byte   $00,$00,$22,$22,$22,$32,$2C,$00; $75 u
        .byte   $00,$00,$22,$92,$14,$8C,$08,$00; $76 v
        .byte   $00,$00,$22,$22,$2A,$2A,$36,$00; $77 w
        .byte   $00,$00,$22,$14,$08,$14,$22,$00; $78 x
        .byte   $00,$00,$22,$92,$14,$8C,$08,$86; $79 y
        .byte   $00,$00,$3E,$10,$08,$04,$3E,$00; $7A z
        .byte   $38,$0C,$0C,$06,$0C,$0C,$38,$00; $7B {
        .byte   $08,$08,$08,$08,$08,$08,$08,$08; $7C |
        .byte   $0E,$18,$18,$30,$18,$18,$0E,$00; $7D }
        .byte   $2C,$1A,$00,$00,$00,$00,$00,$00; $7E ~
        .byte   $7F,$7F,$7F,$7F,$7F,$7F,$7F,$7F; $7F

; ESC pauses until a key is pressed; Ctrl-S toggles the mute flag.
pause_or_mute:
        CMP     #$9B                    ; ESC
        BNE     L6A4F
L6A47:
        LDA     KBD
        BPL     L6A47
        STA     KBDSTRB
L6A4F:
        CMP     #$93                    ; Ctrl-S
        BNE     L6A5B
        LDA     mute_flag
        EOR     #$01
        STA     mute_flag
L6A5B:
        RTS
mute_flag:       .byte   $00

; Scan the lo-res screen for an apple, starting at the head column.
demo_find_apple:
        LDA     head_x
        STA     scan_x
        LDA     #$01
        STA     scan_y
L6A68:
        LDA     scan_y
        LDY     scan_x
        JSR     SCRN
        CMP     #$0F                    ; found one?
        BEQ     L6ABF
        INC     scan_y
        LDA     scan_y
        CMP     #$27
        BNE     L6A68
        LDA     #$01
        STA     scan_y
        DEC     scan_x
        BNE     L6A68
        LDA     head_x
        STA     scan_x
L6A8F:
        LDA     scan_y
        LDY     scan_x
        JSR     SCRN
        CMP     #$0F
        BEQ     L6ABF
        INC     scan_y
        LDA     scan_y
        CMP     #$27
        BNE     L6A8F
        LDA     #$01
        STA     scan_y
        INC     scan_x
        LDA     scan_x
        CMP     #$27
        BNE     L6A8F
        LDA     #$00
        STA     scan_y
        LDA     #$14
        STA     scan_x
L6ABF:
        LDA     scan_x
        STA     apple_x
        LDA     scan_y
        STA     apple_y
        RTS

; Pick a direction towards the apple. Returns I/J/K/M, or a positive value
; to keep going straight.
demo_steer:
        LDA     apple_y
        CMP     head_y
        BEQ     L6AF4
        LDA     #$04
        BCS     L6ADA
        LDA     #$02
L6ADA:
        STA     demo_dir
        JSR     demo_try_dir
        BNE     L6AF4

demo_choose:
        LDA     demo_dir
        CMP     head_dir
        BEQ     L6AEE
        TAX
        LDA     dir_keys,X
L6AEE:
        RTS

; Key for each direction: none, K, I, J, M.
dir_keys:
        .byte   $00,$CB,$C9,$CA,$CD
L6AF4:
        LDA     apple_x
        CMP     head_x
        BCC     L6B13
        LDA     #$01
        STA     demo_dir
        JSR     demo_try_dir
        BEQ     demo_choose
        LDA     #$03
        STA     demo_dir
        JSR     demo_try_dir
        BEQ     demo_choose
        JMP     L6B27
L6B13:
        LDA     #$03
        STA     demo_dir
        JSR     demo_try_dir
        BEQ     demo_choose
        LDA     #$01
        STA     demo_dir
        JSR     demo_try_dir
        BEQ     demo_choose
L6B27:
        LDA     apple_y
        CMP     head_y
        BCC     L6B39
        LDA     #$04
        STA     demo_dir
        JSR     demo_try_dir
        BEQ     demo_choose
L6B39:
        LDA     #$02
        STA     demo_dir
        JSR     demo_try_dir
        BEQ     demo_choose
        LDA     #$04
        STA     demo_dir
        JSR     demo_try_dir
        BEQ     demo_choose
        PLA                             ; nowhere to go: drop the return address
        PLA
        JMP     go_straight

; Z set if the cell in direction demo_dir is free and not a dead end.
demo_try_dir:
        LDX     demo_dir
        LDA     dir_dx,X
        CLC
        ADC     head_x
        STA     new_x
        LDA     dir_dy,X
        CLC
        ADC     head_y
        STA     new_y
        LDY     new_x
        JSR     SCRN
        CMP     #$00
        BEQ     L6B75
        CMP     #$0F
L6B75:
        BEQ     L6B78
L6B77:
        RTS
L6B78:
        LDA     #$00
        STA     flag_tmp
        LDA     new_y
        BEQ     L6B77
        LDY     new_x
        INY
        JSR     SCRN
        CMP     #$00
        BNE     L6B90
        INC     flag_tmp
L6B90:
        LDA     new_y
        LDY     new_x
        DEY
        JSR     SCRN
        CMP     #$00
        BNE     L6BA1
        INC     flag_tmp
L6BA1:
        LDA     new_y
        CLC
        ADC     #$01
        LDY     new_x
        JSR     SCRN
        CMP     #$00
        BNE     L6BB4
        INC     flag_tmp
L6BB4:
        LDA     new_y
        SEC
        SBC     #$01
        LDY     new_x
        JSR     SCRN
        CMP     #$00
        BNE     L6BC7
        INC     flag_tmp
L6BC7:
        LDA     flag_tmp
        BEQ     L6BCF
        LDA     #$00
        RTS
L6BCF:
        LDA     #$01
        RTS
demo_dir:        .byte   $00
scan_x:          .byte   $00
scan_y:          .byte   $00
apple_x:         .byte   $00
apple_y:         .byte   $00

; Draw the time bars on the side walls. Returns the color of the bottom gate.
draw_timer:
        JSR     random_cell
        LDA     #$15
        STA     shape
        LDA     #$02
        STA     color
        LDA     #$00
        STA     cellx
        LDA     #$01
        STA     celly
        LDA     timer
        BPL     L6BF6
        LDA     #$FF
        STA     timer                   ; timer above $7F shows a full bar
        LDA     #$70
L6BF6:
        LSR     A
        LSR     A
        STA     lineend
        INC     lineend
        JSR     draw_vline_hgr
        LDA     #$27
        STA     cellx
        LDA     #$01
        STA     celly
        JSR     draw_vline_hgr
        INC     lineend
        LDA     lineend
        PHA
        STA     celly
        LDA     #$0D
        STA     color
        LDA     #$27
        STA     lineend
        JSR     draw_vline_hgr
        PLA
        STA     celly
        LDA     #$00
        STA     cellx
        JSR     draw_vline_hgr
        LDA     #$27
        LDY     #$14
        JMP     SCRN

; OR an inverted shape over a cell (the lump in the snake).
overlay_apple:
        JSR     load_shape
        LDX     #$00
        LDY     celly
        STX     line
        LDA     hgr_row_lo,Y
        STA     hptr
        LDA     hgr_row_hi,Y
        STA     hptr+1
L6C40:
        LDA     color
        STA     patidx
        LDA     line
        ROR     A
        ROR     patidx
        ASL     patidx
        ASL     patidx
        LDA     cellx
        AND     #$03
        ORA     patidx
        STA     patidx
        LDY     patidx
        LDA     color_patterns,Y
        EOR     #$7F
        LDY     cellx
        AND     shape_buf,X
        ORA     (hptr),Y
        STA     (hptr),Y
        INX
        INC     line
        LDA     hptr+1
        CLC
        ADC     #$04
        STA     hptr+1
        CPX     #$04
        BNE     L6C40
        RTS

; Draw a body segment, with the lump if an apple was just eaten.
draw_body:
        JSR     draw_cell
        LDA     belly_flag
        BEQ     L6C83
        LDA     #$01
        STA     shape
        JSR     overlay_apple
L6C83:
        LDA     #$00
        STA     belly_flag
        RTS

; Plot the head on the apple; start the lump and the swallowing sound.
swallow_apple:
        JSR     PLOT
        LDA     #$01
        STA     belly_flag
        STA     sound_pitch
        RTS

; One unit of move delay, clicking the speaker while a sound is active.
tick_delay:
        LDA     #$14
        STA     delay_count
L6C9A:
        LDA     sound_pitch
        BEQ     L6CBA
        CMP     #$80
        BCS     L6CBA
        DEC     sound_count
        BNE     L6CBA
        LDY     speaker_switch
        LDA     KBD,Y
        INC     sound_pitch
        INC     sound_pitch
        LDA     sound_pitch
        STA     sound_count
L6CBA:
        LDA     sound_pitch
        CMP     #$80
        BCC     L6CC6
        LDA     #$00
        STA     sound_pitch
L6CC6:
        LDA     #$30
        STA     speaker_switch
        LDA     demo_flag               ; both paths select $30, so mute has no effect in this version
        BNE     L6CDA
        LDA     mute_flag
        BNE     L6CDA
        LDA     #$30
        STA     speaker_switch
L6CDA:
        DEC     delay_count
        BNE     L6C9A
        RTS
sound_pitch:     .byte   $00            ; swallowing sound: 0 = off, ends at $80
sound_count:     .byte   $00
delay_count:     .byte   $00
speaker_switch:  .byte   $30            ; $C000 offset used to click ($30 = speaker)
flag_tmp:        .byte   $00            ; plum hit count / free neighbors

; Next coordinate (1-38) from random_table, wrapping at the $FF marker.
random_cell:
        INC     rndptr
        BNE     L6CEB
        INC     rndptr+1
L6CEB:
        LDY     #$00
        LDA     (rndptr),Y
        BPL     L6CFC
        LDA     #<random_table
        STA     rndptr
        LDA     #>random_table
        STA     rndptr+1
        JMP     L6CEB
L6CFC:
        RTS

; Keys chosen by the player (changed by configure_keys).
user_keys:
        .byte   $C9,$CA,$CB,$CD,$88,$95
user_keys_end:   .byte   $00

; What those keys mean: I J K M, left arrow, right arrow.
std_keys:
        .byte   $C9,$CA,$CB,$CD,$88,$95,$00
joyport_flag:    .byte   $00            ; 1 = joyport on

; Move plums, then read keyboard/joyport and apply the key remapping.
read_input:
        JSR     move_plums_get_key
        PHA
        LDA     demo_flag               ; demo: any key or button ends it
        BEQ     L6D2A
        LDA     joyport_flag
        BEQ     L6D23
        LDA     PB0
        BMI     L6D23
        PLA
        LDA     #$92                    ; acts as Ctrl-R
        RTS
L6D23:
        PLA
        BPL     L6D29
        LDA     #$92
        RTS
L6D29:
        RTS
L6D2A:
        PLA
        LDX     #$05
L6D2D:
        CMP     user_keys,X
        BEQ     L6D38
        DEX
        BPL     L6D2D
        JMP     L6D3B
L6D38:
        LDA     std_keys,X
L6D3B:
        CMP     #$80                    ; Ctrl-@ turns the joyport on
        BNE     L6D45
        LDA     #$01
        STA     joyport_flag
        RTS
L6D45:
        CMP     #$8B                    ; Ctrl-K turns the joyport off
        BNE     L6D4F
        LDA     #$00
        STA     joyport_flag
        RTS
L6D4F:
        CMP     #$00
        BPL     read_input_joy
        RTS

read_input_joy:
        LDX     joyport_flag
        BNE     read_joyport
        CMP     #$00
        RTS

; Read the four stick directions; only one may be active.
read_joyport:
        LDY     #$00
        LDA     SETAN1
        LDA     PB1
        BMI     L6D69
        LDX     #$00
        INY
L6D69:
        LDA     PB2
        BMI     L6D71
        LDX     #$03
        INY
L6D71:
        LDA     CLRAN1
        LDA     PB1
        BMI     L6D7C
        LDX     #$01
        INY
L6D7C:
        LDA     PB2
        BMI     L6D84
        LDX     #$02
        INY
L6D84:
        CPY     #$01                    ; ignore diagonals
        BEQ     L6D8B
        LDA     #$00
        RTS
L6D8B:
        LDA     std_keys,X
        RTS

unused_6d8f:
        .res    113,$00

; Lo-res vertical line from celly to lineend at cellx.
lores_vline:
        LDA     celly
        PHA
L6E03:
        LDA     celly
        LDY     cellx
        JSR     PLOT
        LDA     celly
        CMP     lineend
        BEQ     L6E15
        INC     celly
        JMP     L6E03
L6E15:
        PLA
        STA     celly
        RTS

next_level_byte:
        LDY     #$00
        LDA     (lvlptr),Y
        INC     lvlptr
        BNE     L6E23
        INC     lvlptr+1
L6E23:
        RTS

; SETCOL for walls: color 0 stays 0 (a hole), any other color becomes 5.
set_wall_color:
        BEQ     L6E28
        LDA     #$05
L6E28:
        JMP     SETCOL

clear_hires:
        LDA     #$00
        STA     hptr
        LDA     #$20
        STA     hptr+1
        LDY     #$00
L6E35:
        LDA     #$00
        STA     (hptr),Y
        INY
        BNE     L6E35
        INC     hptr+1
        LDA     hptr+1
        CMP     #$40
        BNE     L6E35
        RTS

; Build the border, plums and walls for level_index on both pages.
draw_level:
        JSR     clear_hires
        LDA     #$00
        STA     sound_pitch
        LDA     TXTCLR
        LDA     HIRES
        LDA     TXTPAGE2                ; show the title picture (page 2) while drawing
        LDA     MIXCLR
        LDA     #$04
        STA     cellx
        LDA     #$00
        STA     celly
L6E61:
        DEY                             ; pause
        BNE     L6E61
        DEC     celly
        BNE     L6E61
        DEC     cellx
        BNE     L6E61
        LDA     #$27
        STA     celly
        LDA     #$00
        JSR     set_wall_color
L6E75:
        LDA     #$27
        STA     H2
        LDY     #$00
        LDA     celly
        JSR     HLINE
        DEC     celly
        BPL     L6E75
        LDA     #$14
        STA     WNDTOP
        LDA     #$15
        STA     shape
        LDA     #$0D
        STA     color
        JSR     set_wall_color
        LDA     num_plums
        BEQ     L6EC8
        LDA     #$01
        TAY
        JSR     PLOT
        LDA     num_plums
        CMP     #$01
        BEQ     L6EC8
        LDA     #$01
        LDY     #$26
        JSR     PLOT
        LDA     num_plums
        CMP     #$02
        BEQ     L6EC8
        LDA     #$26
        LDY     #$01
        JSR     PLOT
        LDA     num_plums
        CMP     #$03
        BEQ     L6EC8
        LDA     #$26
        LDY     #$26
        JSR     PLOT
L6EC8:
        LDY     #$00
        LDA     #$00
        JSR     HLINE
        LDY     #$00
        LDA     #$27
        JSR     HLINE
        LDA     #$00
        STA     cellx
        LDA     #$00
        STA     celly
        LDA     #$27
        STA     lineend
        JSR     lores_vline
        LDA     #$00
        STA     celly
        LDA     #$27
        STA     cellx
        JSR     lores_vline
        LDA     #$00
        STA     cellx
        STA     celly
        LDA     #$27
        STA     lineend
        JSR     draw_hline_hgr
        LDA     #$00
        STA     cellx
        LDA     #$27
        STA     celly
        JSR     draw_hline_hgr
        LDA     #$00
        STA     cellx
        STA     celly
        JSR     draw_vline_hgr
        LDA     #$00
        STA     celly
        LDA     #$27
        STA     cellx
        JSR     draw_vline_hgr
        LDA     #$03
        STA     color
        LDA     #$27
        STA     celly
        LDA     #$12
        STA     cellx
        LDA     #$16
        STA     lineend
        JSR     draw_hline_hgr

find_level:
        LDX     level_index
        LDA     #<levels
        STA     lvlptr
        LDA     #>levels
        STA     lvlptr+1
L6F3A:
        DEX
        BEQ     next_command

skip_to_level:
        JSR     next_level_byte
        CMP     #$2A                    ; * separates levels
        BEQ     L6F3A
        JMP     skip_to_level

next_command:
        JSR     next_level_byte
        CMP     #$45                    ; E = end of data
        BNE     cmd_h
        LDX     #$01                    ; start again from level 1
        STX     level_index
        JMP     find_level

cmd_h:
        CMP     #$48                    ; H = horizontal line
        BNE     cmd_v
        JSR     next_level_byte
        STA     color
        JSR     next_level_byte
        STA     cellx
        JSR     next_level_byte
        STA     lineend
        JSR     next_level_byte
        STA     celly
        LDA     color
        JSR     set_wall_color
        LDA     lineend
        STA     H2
        LDA     celly
        LDY     cellx
        JSR     HLINE
        JSR     draw_hline_hgr
        JMP     next_command

cmd_v:
        CMP     #$56                    ; V = vertical line
        BNE     cmd_p
        JSR     next_level_byte
        STA     color
        JSR     next_level_byte
        STA     celly
        JSR     next_level_byte
        STA     lineend
        JSR     next_level_byte
        STA     cellx
        LDA     color
        JSR     set_wall_color
        JSR     lores_vline
        JSR     draw_vline_hgr
        JMP     next_command

cmd_p:
        CMP     #$50                    ; P = single block
        BNE     cmd_t
        JSR     next_level_byte
        STA     color
        JSR     next_level_byte
        STA     cellx
        JSR     next_level_byte
        STA     celly
        LDA     color
        JSR     set_wall_color
        LDA     celly
        LDY     cellx
        JSR     PLOT
        JSR     draw_cell
        JMP     next_command

cmd_t:
        CMP     #$54                    ; T = time per apple
        BNE     cmd_a
        JSR     next_level_byte
        STA     level_time
        JMP     next_command

cmd_a:
        CMP     #$41                    ; A = apple count (added in 2018)
        BNE     cmd_end
        JSR     next_level_byte
        STA     apples_quota
        JSR     next_level_byte
        STA     apples_quota+1
        JMP     next_command

cmd_end:
        CMP     #$2A
        BEQ     L6FF6
        JMP     next_command
L6FF6:
        RTS

; BCD points per level for 0-5 plums.
points_table:
        .byte   $10,$15,$20,$25,$30,$35
apple_value:     .byte   $00,$00        ; BCD, 2 bytes

; apple_value = level * points_table[num_plums], in BCD.
calc_apple_value:
        LDA     #$00
        STA     apple_value
        STA     apple_value+1
        LDX     num_plums
        LDY     level_index
        SED
L700E:
        LDA     points_table,X
        CLC
        ADC     apple_value
        STA     apple_value
        LDA     apple_value+1
        ADC     #$00
        STA     apple_value+1
        DEY
        BNE     L700E
        CLD
        RTS

; Print a BCD byte, suppressing leading zeros (H2 = 0 until one is printed).
print_bcd:
        PHA
        LSR     A
        LSR     A
        LSR     A
        LSR     A
        CMP     #$00
        BEQ     L7030
        STA     H2
L7030:
        PHA
        LDA     H2
        BNE     L7039
        PLA
        JMP     L7040
L7039:
        PLA
        CLC
        ADC     #$B0
        JSR     COUT
L7040:
        PLA
        AND     #$0F
        CMP     #$00
        BEQ     L7049
        STA     H2
L7049:
        PHA
        LDA     H2
        BNE     L7050
        PLA
        RTS
L7050:
        PLA
        CLC
        ADC     #$B0
        JSR     COUT
        RTS

print_zero_if_blank:
        LDA     H2
        BNE     L7061
        LDA     #$B0
        JMP     COUT
L7061:
        RTS

; Print the zero-terminated high-ASCII string that follows the JSR.
print_inline:
        PLA
        STA     strptr
        PLA
        STA     strptr+1
        JSR     VTABCV
L706B:
        INC     strptr
        BNE     L7071
        INC     strptr+1
L7071:
        LDY     #$00
        LDA     (strptr),Y
        BEQ     L707D
        JSR     COUT
        JMP     L706B
L707D:
        LDA     strptr+1
        PHA
        LDA     strptr
        PHA
        RTS

; BCD, 4 bytes, low first
score:
        .byte   $00,$00,$00,$00

; BCD, 4 bytes, low first
high_score:
        .byte   $00,$00,$00,$00
apples_left:     .byte   $00,$00        ; BCD, 2 bytes
snakes_left:     .byte   $00            ; BCD
apples_shown:    .byte   $00,$00        ; apples on screen, BCD, 2 bytes
apples_eaten:    .byte   $00,$00        ; this level, BCD, 2 bytes
apples_quota:    .byte   $00,$00        ; apples needed, BCD, 2 bytes
level_bcd:       .byte   $00            ; level number shown
time_limit:      .byte   $00            ; moves allowed per apple

; score += apple_value (BCD).
add_score:
        SED
        LDA     apple_value
        CLC
        ADC     score
        STA     score
        LDA     apple_value+1           ; carry through 4 BCD bytes
        ADC     score+1
        STA     score+1
        LDA     score+2
        ADC     #$00
        STA     score+2
        LDA     score+3
        ADC     #$00
        STA     score+3
        CLD
        RTS

; Save a new high score to disk if beaten.
update_high_score:
        LDA     score+3
        CMP     high_score+3
        BCC     L70FE
        BNE     L70E3
        LDA     score+2
        CMP     high_score+2
        BCC     L70FE
        BNE     L70E3
        LDA     score+1
        CMP     high_score+1
        BCC     L70FE
        BNE     L70E3
        LDA     score
        CMP     high_score
        BCC     L70FE
L70E3:
        LDA     score
        STA     high_score
        LDA     score+1
        STA     high_score+1
        LDA     score+2
        STA     high_score+2
        LDA     score+3
        STA     high_score+3
        JSR     save_high_score
L70FE:
        RTS

; Draw the four status lines.
print_status:
        LDA     #$14
        STA     CV
        LDA     #$00
        STA     CH
        JSR     print_inline
        hasc    "SCORE:  "
        .byte   $00
        LDA     #$00
        STA     H2
        LDA     score+3
        JSR     print_bcd
        LDA     score+2
        JSR     print_bcd
        LDA     score+1
        JSR     print_bcd
        LDA     score
        JSR     print_bcd
        JSR     print_zero_if_blank
        LDA     #$14
        STA     CH
        JSR     print_inline
        hasc    "HI SCORE:  "
        .byte   $00
        LDA     #$00
        STA     H2
        LDA     high_score+3
        JSR     print_bcd
        LDA     high_score+2
        JSR     print_bcd
        LDA     high_score+1
        JSR     print_bcd
        LDA     high_score
        JSR     print_bcd
        JSR     print_zero_if_blank
        LDA     #$00
        STA     CH
        LDA     #$15
        STA     CV
        JSR     print_inline
        hasc    "APPLES LEFT:  "
        .byte   $00
        LDA     #$00
        STA     H2
        LDA     apples_left+1
        JSR     print_bcd
        LDA     apples_left
        JSR     print_bcd
        JSR     print_zero_if_blank
        LDA     #$A0
        JSR     COUT
        LDA     #$14
        STA     CH
        JSR     print_inline
        hasc    "VALUE:  "
        .byte   $00
        LDA     #$00
        STA     H2
        LDA     apple_value+1
        JSR     print_bcd
        LDA     apple_value
        JSR     print_bcd
        JSR     print_zero_if_blank
        LDA     #$16
        STA     CV
        LDA     #$00
        STA     CH
        JSR     print_inline
        hasc    "SNAKES LEFT:  "
        .byte   $00
        LDA     #$00
        STA     H2
        JSR     print_bcd
        LDA     snakes_left
        JSR     print_bcd
        JSR     print_zero_if_blank
        LDA     #$14
        STA     CH
        JSR     print_inline
        hasc    "LEVEL:  "
        .byte   $00
        LDA     #$00
        STA     H2
        LDA     level_bcd
        JSR     print_bcd
        JSR     print_zero_if_blank
        LDA     #$00
        STA     CV
        JSR     VTABCV
        RTS
demo_shown:      .byte   $00            ; 0 until the opening demo has run

; First call starts the demo behind the title picture. After that, ask
; HOW MANY PLUMS; no answer starts the demo again.
title_menu:
        LDA     demo_shown
        BNE     L721A
        LDA     #$01
        STA     demo_flag
        STA     num_plums
        STA     demo_shown
        RTS
L721A:
        LDA     #$17
        STA     CV
        LDA     #$00
        STA     CH
        JSR     print_inline
        hasc    "          HOW MANY PLUMS (0-4)?"
        .byte   $00
        LDA     #$E8
        STA     cellx
        LDA     #$00
        STA     celly

menu_wait:
        INY
        BNE     menu_wait
        LDA     KBD
        BMI     menu_key
        INC     celly
        BNE     menu_wait
        LDA     joyport_flag
        BEQ     L7282
        LDA     SETAN1
        LDA     PB1
        BMI     L726B
        LDA     #$B1
        JMP     menu_key
L726B:
        LDA     CLRAN1
        LDA     PB1
        BMI     L7278
        LDA     #$B0
        JMP     menu_key
L7278:
        LDA     PB2
        BMI     L7282
        LDA     #$B2
        JMP     menu_key
L7282:
        INC     cellx
        BNE     menu_wait
        LDA     #$01                    ; nobody there: run the demo
        STA     demo_flag
        STA     num_plums
        STA     KBDSTRB
        RTS

menu_key:
        STA     KBDSTRB
        CMP     #$83                    ; Ctrl-C: cheat mode
        BEQ     toggle_cheat
        CMP     #$87                    ; Ctrl-G
        BEQ     toggle_graphics
        CMP     #$91                    ; Ctrl-Q
        BEQ     quit_to_prodos
        CMP     #$C3                    ; C: configure keys
        BEQ     configure_keys
        CMP     #$B0                    ; 0 to 4
        BCC     menu_wait
        CMP     #$B5
        BCS     menu_wait
        SEC
        SBC     #$B0
        STA     num_plums
        LDA     #$00
        STA     demo_flag
        STA     KBDSTRB
        RTS

toggle_cheat:
        LDA     cheat_flag
        EOR     #$01
        STA     cheat_flag
        JSR     buzz
        JMP     menu_wait

; Switch between lo-res and hi-res display (Ctrl-G).
toggle_graphics:
        LDA     graphics_mode
        EOR     #$01
        STA     graphics_mode
        RTS
graphics_mode:   .byte   $01            ; 0 = lo-res, 1 = hi-res

quit_to_prodos:
        SEC
        JSR     IDROUTINE
        BCS     L72E0
        LDA     saved_cyareg
        STA     CYAREG
L72E0:
        JSR     MLI
        .byte   $65                     ; ProDOS QUIT
        .word   quit_parms
        .byte   $00,$BD                 ; never reached

; ProDOS QUIT parameters
quit_parms:
        .byte   $04,$00,$00,$00,$00,$00,$00

; Let the player redefine the six control keys.
configure_keys:
        JSR     clear_hires
        LDA     MIXCLR
        JSR     hook_hires_text
        LDA     #$01
        STA     CV
        JSR     print_inline
        .byte   $8D
        hasc    "      ABSOLUTE            RELATIVE"
        .byte   $8D
        hasc    "      DIRECTION           DIRECTION"
        .byte   $8D,$8D,$8D,$8D
        hasc    "          "
        .byte   $E2,$8D,$8D
        hasc    "        "
        .byte   $E4
        hasc    " + "
        .byte   $E5
        hasc    "               "
        .byte   $E4
        hasc    "   "
        .byte   $E5,$8D,$8D
        hasc    "          "
        .byte   $E3,$8D,$8D,$8D,$8D,$8D,$8D,$8D
        hasc    "     PRESS THE KEY FOR THIS FUNCTION"
        .byte   $00
        LDX     #$00
L73B3:
        LDA     user_keys,X
        JSR     show_key
        INX
        CPX     #$06
        BNE     L73B3
        LDA     #$0C
        STA     color
        LDA     #$02
        STA     shape
        LDA     #$12
        STA     celly
        LDA     #$1E
        STA     cellx
        JSR     draw_cell
        LDA     #$13
        STA     celly
        LDA     #$1D
        STA     lineend
        LDA     #$0A
        STA     shape
        JSR     draw_vline_hgr
        LDA     #$0E
        STA     shape
        JSR     draw_cell
        LDX     #$00
L73E9:
        JSR     prompt_key
        STA     user_keys,X
        JSR     show_key
        INX
        CPX     #$06
        BNE     L73E9
        LDA     #$F0
        STA     CSWL
        LDA     #$FD
        STA     CSWH
        RTS

; Show key A in configuration field X.
show_key:
        STX     cellx
        CMP     #$88
        BNE     L7408                   ; left arrow symbol
        LDA     #$E6
L7408:
        CMP     #$95
        BNE     L740E                   ; right arrow symbol
        LDA     #$E7
L740E:
        PHA
        LDA     key_col,X
        STA     CH
        LDA     key_row,X
        STA     CV
        JSR     VTABCV
        PLA
        JSR     COUT
        LDX     cellx
        RTS

; Columns where the chosen keys are shown.
key_col:
        .byte   $0A,$06,$0E,$0A,$1A,$22

key_row:
        .byte   $05,$09,$09,$0D,$09,$09

; Columns of the flashing prompts.
prompt_col:
        .byte   $0A,$08,$0C,$0A,$1C,$20

prompt_row:
        .byte   $07,$09,$09,$0B,$09,$09

prompt_char:
        .byte   $E2,$E4,$E5,$E3,$E4,$E5

; Flash the prompt in field X until a usable key is pressed.
prompt_key:
        STX     cellx
        LDA     prompt_col,X
        STA     CH
        LDA     prompt_row,X
        STA     CV
        JSR     VTABCV
        LDX     cellx
        LDA     #$A0
        JSR     COUT
        LDY     #$00
L7459:
        DEX
        BNE     L7459
        LDA     #$41
        BEQ     L747C
        DEY
        BNE     L7459
        LDX     cellx
        LDA     prompt_col,X
        STA     CH
        LDA     prompt_row,X
        STA     CV
        JSR     VTABCV
        LDX     cellx
        LDA     prompt_char,X
        JSR     COUT
        LDY     #$00
L747C:
        DEX
        BNE     L747C
        LDA     KBD
        BMI     L748C
        DEY
        BNE     L747C
        LDX     cellx
        JMP     prompt_key
L748C:
        STA     KBDSTRB
        CMP     #$A1                    ; control and space keys are not allowed
        BCS     L74A0
        CMP     #$88
        BEQ     L74A0
        CMP     #$95
        BEQ     L74A0
        LDX     cellx
        JMP     prompt_key
L74A0:
        LDX     cellx
        RTS

add_snake:
        SED
        LDA     snakes_left
        CLC
        ADC     #$01
        STA     snakes_left
        CLD
        JMP     extra_snake_sound       ; play the sound and return

; Put an apple in a random empty cell.
place_apple:
        JSR     random_cell
        STA     cellx
        JSR     random_cell
        STA     celly
        LDA     celly
        LDY     cellx
        JSR     SCRN
        BNE     place_apple             ; occupied: try again
        LDA     #$0F                    ; apple color
        JSR     SETCOL
        LDA     celly
        LDY     cellx
        JSR     PLOT
        LDA     #$01
        STA     shape
        LDA     #$09
        STA     color
        JSR     draw_cell
        SED
        LDA     apples_shown
        CLC
        ADC     #$01
        STA     apples_shown
        LDA     apples_shown+1
        ADC     #$00
        STA     apples_shown+1
        CLD
        RTS

load_high_score:
        LDA     #$CA
        STA     rw_command
        BNE     high_score_io

save_high_score:
        LDA     #$CB
        STA     rw_command

high_score_io:
        JSR     MLI
        .byte   $C8                     ; ProDOS OPEN
        .word   open_parms
        BCS     high_score_error
        LDA     open_ref
        STA     rw_ref
        STA     close_ref
        JSR     MLI
rw_command:
        .byte   $CA                     ; ProDOS READ/WRITE
        .word   rw_parms
        BCS     high_score_error
        LDA     rw_actual               ; all 4 bytes read?
        CMP     #$04
        BNE     high_score_error
        LDA     rw_actual+1
        BNE     high_score_error

close_all:
        JSR     MLI
        .byte   $CC                     ; ProDOS CLOSE
        .word   close_parms
        RTS

high_score_error:
        JSR     close_all               ; missing or bad file: high score = 0
        LDA     #$00
        STA     high_score
        STA     high_score+1
        STA     high_score+2
        STA     high_score+3
        RTS

; ProDOS OPEN parameters
open_parms:
        .byte   3
        .word   high_score_name,$9600
open_ref:        .byte   $00
rw_parms:        .byte   $04            ; READ/WRITE parameters

rw_ref:
        .byte   $00
        .word   high_score,4            ; buffer, length
rw_actual:       .byte   $00,$00        ; bytes transferred
close_parms:     .byte   $01
close_ref:       .byte   $00

high_score_name:
        .byte   7,"SB.HIGH"
saved_cyareg:    .byte   $00

; Program entry: the JMP at $4000 comes here. It repairs the title picture
; bytes that the JMP occupied.
start:
        LDA     #$55
        STA     title_image
        STA     title_image+2
        LDA     #$2A
        STA     title_image+1
        LDA     MLI
        CMP     #$4C                    ; no ProDOS: leave
        BEQ     L7569
        JMP     BASIC
L7569:
        JSR     load_high_score
        LDA     #<reset_entry
        STA     SOFTEV
        LDA     #>reset_entry
        STA     SOFTEV+1
        EOR     #$A5
        STA     PWREDUP

; Reset vector points here.
reset_entry:
        SEC
        JSR     IDROUTINE
        BCS     L758C
        LDA     CYAREG
        STA     saved_cyareg
        AND     #$7F                    ; IIgs: slow to 1 MHz
        STA     CYAREG
L758C:
        LDA     TXTCLR
        LDA     MIXCLR
        LDA     TXTPAGE2
        LDA     HIRES
        JSR     clear_hires
        LDA     #$F0
        STA     CSWL
        LDA     #$FD
        STA     CSWH

new_game:
        JSR     seed_random
        JSR     update_high_score
        LDA     #$01
        STA     level_index
        STA     level_bcd
        LDA     #$00
        STA     score
        STA     score+1
        STA     score+2
        STA     score+3
        LDA     #$02                    ; 2 spare snakes
        STA     snakes_left
        LDA     #$00
        STA     apples_shown

next_level:
        LDA     snakes_left
        STA     snakes_at_start
        LDA     #$10                    ; 10 apples (BCD) unless the level says otherwise
        STA     apples_quota
        LDA     #$00
        STA     apples_quota+1

; Also used to retry a level after a crash.
start_level:
        LDA     #$00
        STA     apples_shown
        STA     apples_shown+1
        STA     apples_eaten
        STA     apples_eaten+1
        JSR     draw_level
        LDA     apples_quota
        STA     apples_left
        LDA     apples_quota+1
        STA     apples_left+1
        LDA     level_time
        STA     time_limit
        JSR     calc_apple_value
        LDA     TXTPAGE1                ; switch from title page to the game
        LDX     graphics_mode
        LDA     LORES,X
        LDA     MIXSET
        JSR     place_apple
        JSR     draw_cell
        LDA     #$52                    ; starting speed
        STA     speed
        LDA     #$00
        STA     belly_flag
        LDA     time_limit
        STA     timer
        LDA     #$14
        STA     WNDTOP
        JSR     HOME
        JSR     print_status
        JSR     init_snake
        JMP     check_result

continue_level:
        LDA     time_limit
        STA     timer
        LDA     #$14
        STA     WNDTOP
        JSR     HOME
        JSR     print_status
        LDA     speed
        CMP     #$03
        BCC     resume_snake
        SEC
        SBC     #$02                    ; a little faster after every apple
        STA     speed

resume_snake:
        JSR     move_loop_entry

check_result:
        LDA     result
        CMP     #$0F
        BEQ     ate_apple
        JMP     check_level_done

ate_apple:
        SED
        LDA     apples_shown
        SEC
        SBC     #$01
        STA     apples_shown
        LDA     apples_shown+1
        SBC     #$00
        STA     apples_shown+1
        LDA     apples_left
        SEC
        SBC     #$01
        STA     apples_left
        LDA     apples_left+1
        SBC     #$00
        STA     apples_left+1
        LDA     apples_eaten
        CLC
        ADC     #$01
        STA     apples_eaten
        LDA     apples_eaten+1
        ADC     #$00
        STA     apples_eaten+1
        CLD
        LDA     apples_eaten+1
        BNE     L769F
        LDA     apples_eaten
        CMP     #$11                    ; after 10 apples (BCD 10) no more points
        BCS     L769F
        JSR     add_score
L769F:
        LDA     grow_count
        CLC
        ADC     #$0A                    ; grow by 10
        STA     grow_count
        LDA     apples_left
        BNE     L76E8
        LDA     apples_left+1
        BNE     L76E8
        LDA     #$06                    ; quota met: open the top gate
        STA     color
        LDA     #$00
        STA     celly
        LDA     #$12
        STA     cellx
        LDA     #$16
        STA     lineend
        LDA     #$15
        STA     shape
        JSR     draw_hline_hgr
        LDA     #$00
        STA     color
        LDA     #$14
        STA     cellx
        JSR     draw_cell
        LDA     #$FF                    ; plenty of time to leave
        STA     time_limit
        LDA     #$00
        JSR     SETCOL
        LDA     #$00
        LDY     #$14
        JSR     PLOT
        JMP     continue_level
L76E8:
        LDA     apples_shown
        BEQ     L76F0
        JMP     continue_level
L76F0:
        LDA     apples_shown+1
        BEQ     L76F8
        JMP     continue_level
L76F8:
        JSR     place_apple
        JMP     continue_level

check_level_done:
        CMP     #$00
        BNE     check_timeout
        LDX     #$00

; X=0 normal completion, X=1 skipped with N (no bonus).
advance_level:
        SED
        CLC
        LDA     level_bcd
        ADC     #$01
        STA     level_bcd
        CLD
        INC     level_index
        CPX     #$00
        BNE     L7724
        LDA     snakes_left
        CMP     snakes_at_start         ; none lost on this level?
        BNE     L7721
        JSR     award_bonus
L7721:
        JSR     add_snake
L7724:
        JMP     next_level

check_timeout:
        CMP     #$FE
        BNE     check_quit
        LDA     apples_left+1
        BNE     L7735
        LDA     apples_left
        BEQ     check_quit
L7735:
        SED                             ; out of time: 3 more apples to eat
        LDA     apples_quota
        CLC
        ADC     #$03
        STA     apples_quota
        LDA     apples_quota+1
        ADC     #$00
        STA     apples_quota+1
        LDA     apples_left
        CLC
        ADC     #$03
        STA     apples_left
        LDA     apples_left+1
        ADC     #$00
        STA     apples_left+1
        CLD
        JSR     place_apple
        JSR     place_apple
        JSR     place_apple
        JMP     continue_level

check_quit:
        LDA     result
        CMP     #$FF
        BNE     L776F
        JMP     new_game
L776F:
        CMP     #$FE                    ; ($FE with no apples left)
        BNE     crashed
        JMP     continue_level

crashed:
        LDA     demo_flag               ; demo: no prompt
        BNE     lose_snake
        LDA     #$17
        STA     CV
        LDA     #$00
        STA     CH
        JSR     print_inline
        .byte   $03,$12,$01,$13,$08
        hasc    " PRESS SPACE TO CONTINUE"
        .byte   $00

crash_wait:
        LDA     joyport_flag
        BEQ     L77AE
        LDA     PB0
        BPL     lose_snake
L77AE:
        LDA     KBD
        BPL     crash_wait
        STA     KBDSTRB
        CMP     #$A0                    ; space: try again
        BEQ     lose_snake
        CMP     #$D1                    ; Q
        BEQ     L77D5
        CMP     #$87                    ; Ctrl-G
        BEQ     crash_toggle_graphics
        CMP     #$CE                    ; N: skip level
        BNE     crash_wait
        LDX     #$01
        JMP     advance_level

lose_snake:
        LDA     cheat_flag
        BNE     L77E3
        LDA     snakes_left             ; no snakes left: game over
        BNE     L77D8
L77D5:
        JMP     new_game
L77D8:
        SED
        LDA     snakes_left
        SEC
        SBC     #$01
        STA     snakes_left
        CLD
L77E3:
        JMP     start_level

crash_toggle_graphics:
        JSR     toggle_graphics
        JMP     lose_snake
cheat_flag:      .byte   $00            ; 1 = snakes are not lost
bonus_value:     .byte   $00,$00        ; BCD, 2 bytes
snakes_at_start: .byte   $00            ; snakes when the level began

; Level finished without losing a snake: bonus = 2 * apple value.
award_bonus:
        SED
        CLC
        LDA     apple_value
        ADC     apple_value
        STA     bonus_value
        LDA     apple_value+1
        ADC     apple_value+1
        STA     bonus_value+1
        CLD
        JSR     add_score
        JSR     add_score
        JSR     print_status
        LDA     #$01                    ; draw the bonus box
        STA     shape
        LDA     #$09
        STA     color
        LDA     #$0D
        STA     cellx
        LDA     #$10
        STA     celly
        LDA     #$1A
        STA     lineend
        JSR     draw_hline_hgr
        LDA     #$0D
        STA     cellx
        LDA     #$15
        STA     celly
        JSR     draw_hline_hgr
        LDA     #$10
        STA     celly
        LDA     #$15
        STA     lineend
        JSR     draw_vline_hgr
        LDA     #$0D
        STA     cellx
        LDA     #$10
        STA     celly
        JSR     draw_vline_hgr
        LDA     #$00
        STA     color
        LDA     #$19
        STA     lineend
        LDA     #$11
        STA     celly
        LDA     #$0E
        STA     cellx
        JSR     draw_hline_hgr
        LDA     #$0E
        STA     cellx
        INC     celly
        JSR     draw_hline_hgr
        LDA     #$0E
        STA     cellx
        INC     celly
        JSR     draw_hline_hgr
        LDA     #$0E
        STA     cellx
        INC     celly
        JSR     draw_hline_hgr
        LDA     #$0F
        STA     CH
        LDA     #$09
        STA     CV
        JSR     hook_hires_text
        JSR     print_inline
        hasc    "BONUS: "
        .byte   $00
        LDA     #$00
        STA     H2
        LDA     bonus_value+1
        JSR     print_bcd
        LDA     bonus_value
        JSR     print_bcd
        LDA     #$F0
        STA     CSWL
        LDA     #$FD
        STA     CSWH

buzz:
        LDA     #$20
        STA     cellx
L78A6:
        LDX     #$80
L78A8:
        TXA
        TAY
L78AA:
        DEY
        BNE     L78AA
        LDY     speaker_switch
        LDA     KBD,Y
        DEX
        BNE     L78A8
        DEC     cellx
        BNE     L78A6
        RTS

; Keep rndptr inside random_table, then show the menu.
seed_random:
        LDA     rndptr+1
        CMP     #$8F
        BCS     L78C5
        CMP     #$88
        BCS     L78CB
L78C5:
        LDA     rndptr
        AND     #$DE
        STA     rndptr
L78CB:
        LDA     rndptr+1
        AND     #$8F
        ORA     #$88
        STA     rndptr+1
        JMP     title_menu

unused_78d6:
        .res    3882,$00

; Coordinates 1-38, ended by $FF.
random_table:
        .byte   $0C,$1B,$11,$1A,$0C,$0A,$1A,$02,$13,$0B,$1D,$1D,$18,$04,$1B,$1B
        .byte   $0A,$06,$10,$11,$03,$07,$03,$0E,$26,$1F,$13,$03,$26,$1C,$10,$16
        .byte   $09,$18,$1A,$11,$01,$13,$17,$1F,$25,$07,$1B,$0B,$1B,$1B,$04,$21
        .byte   $26,$20,$0F,$0B,$10,$15,$10,$1F,$15,$02,$0B,$12,$1C,$06,$03,$0F
        .byte   $10,$21,$17,$23,$1B,$0A,$09,$1C,$14,$1D,$22,$0C,$0D,$16,$01,$0E
        .byte   $21,$0C,$0E,$1A,$0F,$14,$1E,$01,$15,$15,$16,$03,$05,$10,$11,$0C
        .byte   $24,$17,$1C,$26,$10,$06,$10,$0F,$1D,$0C,$17,$02,$0C,$04,$16,$20
        .byte   $26,$02,$09,$0F,$1E,$08,$13,$0B,$1B,$0D,$24,$0E,$15,$1A,$17,$17
        .byte   $09,$14,$23,$19,$13,$16,$1D,$15,$08,$25,$0A,$16,$24,$0A,$06,$09
        .byte   $0C,$06,$21,$19,$07,$24,$1D,$10,$1C,$16,$19,$21,$25,$14,$12,$03
        .byte   $0B,$0B,$26,$1F,$15,$26,$14,$19,$12,$23,$11,$04,$1C,$12,$11,$0C
        .byte   $0F,$06,$25,$1A,$03,$1D,$12,$07,$13,$04,$02,$23,$20,$0C,$23,$03
        .byte   $07,$22,$21,$02,$24,$19,$1D,$1C,$01,$01,$18,$0D,$0A,$20,$23,$18
        .byte   $02,$01,$0C,$22,$08,$12,$05,$26,$0C,$1F,$1B,$03,$14,$21,$24,$05
        .byte   $04,$11,$07,$04,$06,$0A,$0E,$04,$14,$05,$05,$23,$1F,$05,$11,$12
        .byte   $26,$23,$10,$0D,$03,$21,$14,$1E,$1D,$07,$0F,$22,$21,$02,$0C,$06
        .byte   $1B,$1B,$03,$05,$0C,$15,$0B,$26,$04,$05,$02,$0D,$19,$10,$15,$0B
        .byte   $24,$04,$15,$1E,$12,$1D,$1D,$1E,$02,$11,$1B,$1F,$03,$09,$21,$18
        .byte   $18,$1C,$18,$17,$1E,$07,$18,$20,$0F,$10,$03,$23,$13,$12,$1E,$1D
        .byte   $1D,$1C,$0E,$0A,$06,$1A,$1C,$05,$0D,$21,$07,$03,$12,$09,$10,$12
        .byte   $21,$0D,$0D,$04,$21,$02,$13,$14,$0C,$18,$0B,$26,$16,$1E,$01,$19
        .byte   $04,$01,$26,$06,$23,$0D,$0C,$1C,$01,$12,$15,$17,$10,$24,$01,$0B
        .byte   $09,$16,$06,$20,$26,$18,$03,$10,$1E,$20,$26,$02,$0E,$02,$13,$02
        .byte   $08,$1D,$1E,$23,$07,$01,$22,$01,$10,$26,$10,$13,$05,$02,$19,$14
        .byte   $23,$04,$24,$05,$1F,$1F,$07,$13,$1F,$22,$11,$09,$13,$1F,$06,$15
        .byte   $1A,$18,$0F,$06,$19,$26,$21,$1E,$0F,$26,$09,$12,$0C,$06,$11,$13
        .byte   $15,$08,$0A,$15,$1B,$0F,$26,$04,$05,$12,$04,$0D,$22,$0D,$06,$14
        .byte   $0A,$11,$08,$01,$23,$21,$02,$11,$11,$1C,$14,$19,$0E,$02,$04,$1A
        .byte   $05,$15,$13,$13,$0B,$06,$19,$16,$03,$1E,$01,$21,$0F,$03,$0B,$23
        .byte   $14,$10,$0D,$11,$1D,$1D,$11,$13,$0F,$19,$0B,$0D,$09,$10,$1C,$0B
        .byte   $09,$12,$20,$02,$0E,$1D,$15,$22,$17,$18,$08,$0E,$03,$0D,$26,$08
        .byte   $19,$09,$0C,$14,$0B,$1B,$18,$19,$24,$01,$22,$02,$11,$0D,$19,$18
        .byte   $21,$24,$16,$02,$25,$1A,$23,$09,$11,$02,$12,$0F,$08,$21,$07,$09
        .byte   $07,$15,$25,$20,$0A,$16,$0B,$1F,$1F,$06,$18,$1A,$04,$16,$1E,$1A
        .byte   $11,$1F,$21,$01,$1E,$23,$1D,$05,$05,$13,$04,$13,$05,$0C,$26,$10
        .byte   $04,$05,$24,$0D,$16,$26,$01,$07,$1D,$19,$19,$15,$07,$02,$1F,$26
        .byte   $0B,$0B,$15,$24,$12,$01,$21,$07,$0A,$23,$07,$26,$07,$26,$23,$07
        .byte   $17,$0A,$0D,$04,$01,$06,$0D,$01,$0F,$14,$0C,$11,$0A,$14,$02,$0D
        .byte   $23,$26,$0D,$22,$26,$10,$23,$07,$08,$1C,$22,$0E,$0F,$03,$1D,$16
        .byte   $0B,$20,$1F,$13,$21,$1D,$1E,$26,$17,$24,$11,$16,$01,$19,$25,$1C
        .byte   $1C,$12,$0C,$1A,$20,$20,$26,$20,$21,$0A,$03,$1F,$14,$03,$24,$1F
        .byte   $20,$0A,$21,$22,$17,$11,$1B,$05,$1D,$04,$08,$10,$18,$0B,$1D,$26
        .byte   $1A,$1F,$24,$25,$07,$05,$25,$1B,$19,$19,$1C,$01,$0D,$11,$22,$0D
        .byte   $21,$01,$1A,$13,$1F,$17,$15,$03,$01,$15,$16,$21,$1E,$20,$12,$0D
        .byte   $12,$20,$26,$26,$0E,$05,$03,$11,$03,$04,$16,$13,$13,$08,$08,$25
        .byte   $04,$15,$05,$12,$21,$0B,$1F,$0E,$23,$1A,$1D,$12,$12,$05,$16,$1C
        .byte   $1D,$11,$03,$25,$13,$13,$17,$20,$08,$0B,$1B,$0F,$12,$0C,$01,$16
        .byte   $1A,$01,$0D,$1F,$10,$1A,$13,$26,$01,$1B,$0E,$26,$22,$08,$01,$20
        .byte   $17,$10,$12,$07,$04,$0E,$23,$11,$09,$18,$15,$0D,$19,$0B,$0A,$1D
        .byte   $26,$06,$13,$1E,$0B,$0F,$1C,$03,$08,$1B,$21,$0E,$0E,$17,$15,$02
        .byte   $17,$16,$05,$23,$02,$21,$09,$17,$02,$16,$1B,$07,$13,$15,$21,$13
        .byte   $03,$12,$11,$0C,$20,$1B,$25,$0E,$0A,$0C,$05,$02,$22,$02,$25,$10
        .byte   $0D,$15,$06,$0D,$18,$1D,$04,$0F,$16,$0C,$09,$14,$12,$1D,$0E,$08
        .byte   $22,$05,$13,$03,$06,$1F,$17,$0D,$22,$09,$25,$1E,$1F,$1D,$24,$07
        .byte   $02,$24,$12,$16,$07,$25,$20,$1F,$0A,$0B,$15,$22,$18,$0C,$04,$1D
        .byte   $13,$23,$12,$0E,$17,$1E,$20,$1E,$15,$19,$0E,$14,$03,$23,$1B,$0F
        .byte   $05,$1E,$01,$09,$24,$18,$19,$01,$05,$07,$0C,$0C,$23,$08,$02,$1A
        .byte   $0A,$20,$20,$0D,$19,$02,$14,$05,$11,$0D,$06,$19,$0D,$1C,$09,$21
        .byte   $19,$01,$14,$10,$1F,$22,$09,$25,$1C,$0E,$02,$06,$11,$1B,$22,$1D
        .byte   $18,$0B,$11,$0E,$14,$07,$24,$11,$23,$0A,$1C,$0B,$1A,$19,$04,$03
        .byte   $0D,$12,$1C,$10,$0E,$23,$09,$0B,$12,$05,$16,$0D,$05,$0F,$05,$22
        .byte   $0F,$23,$1D,$16,$26,$16,$15,$04,$11,$10,$1A,$25,$22,$1E,$02,$26
        .byte   $11,$18,$26,$0D,$23,$08,$03,$07,$21,$05,$0E,$0B,$23,$19,$06,$09
        .byte   $18,$24,$1B,$0B,$10,$03,$06,$22,$16,$15,$23,$10,$13,$02,$1C,$05
        .byte   $19,$0D,$0A,$18,$04,$1C,$0F,$01,$08,$06,$09,$12,$11,$06,$08,$18
        .byte   $24,$20,$03,$14,$18,$1A,$07,$0A,$10,$21,$22,$0F,$15,$1C,$1D,$05
        .byte   $20,$21,$11,$18,$0B,$0E,$1D,$11,$04,$20,$16,$07,$07,$1C,$1D,$10
        .byte   $1F,$06,$14,$09,$22,$19,$09,$02,$09,$03,$26,$24,$11,$10,$0E,$05
        .byte   $23,$11,$20,$04,$05,$22,$0A,$0C,$17,$0D,$0A,$13,$10,$10,$25,$02
        .byte   $10,$0D,$0F,$17,$02,$23,$03,$22,$14,$07,$22,$13,$15,$1F,$0D,$0D
        .byte   $10,$1C,$16,$0E,$1B,$13,$12,$1B,$0B,$0C,$11,$14,$1B,$13,$24,$25
        .byte   $11,$09,$0B,$11,$13,$1A,$25,$26,$0D,$12,$14,$24,$1D,$26,$05,$0B
        .byte   $14,$0E,$19,$0F,$1B,$12,$1F,$09,$14,$14,$07,$1C,$26,$0E,$10,$15
        .byte   $03,$20,$06,$19,$0F,$03,$16,$0C,$15,$1E,$23,$11,$18,$1B,$1D,$15
        .byte   $0A,$20,$06,$0E,$10,$07,$17,$24,$0D,$13,$01,$12,$07,$06,$04,$1D
        .byte   $18,$05,$0F,$15,$0E,$13,$22,$0D,$0C,$10,$11,$1F,$1D,$23,$11,$0B
        .byte   $14,$20,$14,$16,$26,$24,$1D,$07,$03,$0C,$07,$1A,$03,$18,$06,$25
        .byte   $21,$0C,$18,$0C,$19,$1D,$14,$07,$09,$20,$16,$1B,$1E,$1D,$0B,$1F
        .byte   $21,$25,$15,$25,$0E,$10,$07,$11,$07,$1A,$15,$18,$07,$22,$18,$16
        .byte   $18,$18,$23,$23,$12,$1E,$20,$22,$04,$12,$07,$01,$18,$08,$0C,$12
        .byte   $10,$26,$0D,$19,$21,$11,$18,$1C,$13,$0C,$04,$13,$1D,$09,$0A,$11
        .byte   $1F,$08,$25,$0D,$1F,$0E,$0A,$0A,$15,$1A,$04,$09,$0F,$0B,$23,$12
        .byte   $02,$0D,$16,$24,$16,$08,$19,$26,$0E,$21,$1B,$02,$20,$24,$0C,$16
        .byte   $12,$15,$25,$18,$0B,$08,$08,$03,$12,$13,$07,$1A,$0E,$15,$1B,$21
        .byte   $1C,$24,$11,$1F,$16,$03,$1B,$11,$19,$0E,$17,$25,$18,$1F,$18,$17
        .byte   $16,$15,$0C,$08,$11,$15,$0B,$1F,$13,$18,$1C,$0C,$1D,$17,$18,$20
        .byte   $0E,$20,$23,$26,$17,$1E,$07,$22,$1F,$25,$06,$02,$18,$25,$26,$09
        .byte   $1C,$1C,$22,$24,$1A,$25,$04,$0A,$17,$1E,$05,$05,$24,$14,$1B,$25
        .byte   $17,$19,$0B,$12,$24,$0F,$04,$17,$10,$1E,$0A,$1C,$17,$07,$19,$0E
        .byte   $16,$16,$0C,$1C,$18,$06,$17,$1E,$19,$18,$15,$01,$15,$25,$01,$10
        .byte   $19,$1D,$0E,$1C,$11,$23,$16,$03,$07,$1A,$16,$19,$09,$24,$22,$1E
        .byte   $24,$15,$23,$1B,$14,$23,$14,$1D,$0E,$0A,$1F,$24,$1E,$19,$19,$02
        .byte   $03,$20,$02,$0B,$10,$02,$25,$17,$11,$1E,$11,$1E,$02,$20,$12,$1D
        .byte   $02,$23,$0A,$0C,$16,$03,$26,$20,$0F,$0B,$16,$10,$21,$18,$02,$05
        .byte   $21,$26,$14,$10,$03,$09,$10,$04,$04,$20,$16,$21,$1E,$17,$22,$24
        .byte   $14,$23,$20,$07,$01,$21,$17,$18,$0D,$05,$26,$05,$26,$03,$0C,$1C
        .byte   $17,$08,$05,$19,$18,$25,$01,$0B,$1D,$26,$0A,$0A,$08,$08,$03,$04
        .byte   $21,$02,$26,$20,$04,$0B,$1B,$1C,$01,$0B,$1D,$0F,$19,$24,$09,$18
        .byte   $24,$1A,$05,$13,$1C,$1B,$05,$0A,$04,$16,$1E,$0F,$13,$23,$17,$23
        .byte   $24,$0F,$08,$06,$25,$10,$23,$02,$19,$05,$25,$06,$21,$02,$02,$24
        .byte   $22,$06,$26,$08,$15,$15,$22,$21,$04,$0F,$17,$04,$09,$25,$1D,$24
        .byte   $1E,$05,$05,$13,$05,$0E,$01,$19,$0D,$0B,$19,$23,$06,$1F,$06,$23
        .byte   $18,$1D,$25,$16,$0C,$19,$0B,$1F,$1A,$14,$14,$14,$18,$20,$0A,$1A
        .byte   $13,$19,$08,$23,$07,$16,$20,$09,$13,$1D,$14,$07,$17,$22,$09,$1E
        .byte   $02,$0B,$02,$17,$0C,$12,$10,$07,$13,$1C,$04,$16,$15,$25,$06,$10
        .byte   $1F,$23,$0E,$14,$07,$02,$01,$13,$17,$07,$06,$0E,$23,$18,$1C,$15
        .byte   $1E,$19,$05,$22,$06,$07,$24,$12,$17,$0C,$24,$1A,$21,$0F,$24,$12
        .byte   $13,$09,$14,$0C,$1A,$09,$22,$08,$01,$0B,$14,$10,$1B,$1F,$0B,$0B
        .byte   $14,$0E,$10,$25,$04,$08,$14,$01,$20,$1F,$1E,$15,$20,$08,$0E,$21
        .byte   $20,$1B,$08,$19,$17,$20,$14,$1D,$06,$12,$1C,$21,$19,$09,$09,$06
        .byte   $24,$09,$16,$20,$12,$18,$04,$0E,$1A,$15,$0A,$22,$25,$0E,$0A,$16
        .byte   $01,$0C,$1E,$20,$0D,$03,$03,$24,$24,$25,$13,$0C,$21,$22,$13,$1C
        .byte   $22,$0C,$24,$1E,$08,$1F,$0F,$14,$25,$1C,$1C,$20,$01,$0F,$13,$17
        .byte   $03,$1F,$04,$1C,$17,$1F,$05,$03,$04,$1C,$17,$16,$09,$05,$1E,$0A
        .byte   $1F,$14,$14,$0E,$1C,$03,$14,$1A,$09,$06,$24,$1F,$0C,$21,$25,$25
        .byte   $25,$0F,$25,$0F,$21,$25,$14,$20,$17,$09,$1A,$25,$25,$0F,$15,$0E
        .byte   $0D,$24,$0C,$25,$0D,$1C,$20,$25,$0F,$1E,$24,$21,$08,$0E,$08,$04
        .byte   $22,$04,$0A,$01,$0F,$21,$0E,$1A,$0C,$0A,$22,$01,$0E,$04,$06,$09
        .byte   $01,$17,$25,$1F,$1C,$09,$0B,$04,$20,$1A,$22,$1F,$25,$03,$01,$1B
        .byte   $1E,$22,$06,$1B,$1B,$0F,$17,$24,$0F,$22,$01,$0A,$01,$17,$09,$17
        .byte   $1B,$1B,$08,$12,$08,$1B,$1E,$0D,$0F,$17,$06,$06,$08,$17,$1E,$09
        .byte   $1A,$06,$0A,$1E,$0A,$1C,$01,$06,$1C,$08,$01,$1E,$1A,$06,$0A,$06
        .byte   $1E,$1F,$0F,$0D,$09,$12,$0A,$22,$22,$0A,$0A,$1B,$08,$08,$1B,$22
        .byte   $1E,$1F,$1F,$0A,$1E,$0A,$22,$0F,$0A,$1B,$08,$22,$08,$1A,$1A,$0D
        .byte   $1A,$0F,$1E,$1B,$1B,$12,$1B,$1E,$08,$08,$0F,$08,$0F,$08,$08,$1A
        .byte   $1A,$0F,$1B,$12,$0F,$0A,$1A,$1B,$1A,$1A,$1A,$1A,$1A,$1A,$FF

unused_8fdf:
        .res    32,$00
        .byte   $E6

; Built-in copy; the loader replaces it with the LEVELS file.
levels:
        .include "levels_builtin.inc"
