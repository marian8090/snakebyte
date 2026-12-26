; Snake Byte level data
;
; T time | * end of level | H color,x1,x2,y | V color,y1,y2,x
; P color,x,y | A apples (BCD) | E end. The grid is 40x40; color 0 cuts a hole.

        .org    $9000
; Level 1: no walls, only the settings before the first *
        .byte   'T',$64                 ; moves allowed per apple
        .byte   'A',$05,$00             ; apples needed (BCD, low first)

; Level 2
        .byte   '*'
        .byte   'H',13,10,30,20         ; color, x1, x2, y

; Level 3
        .byte   '*'
        .byte   'H',11,10,30,20
        .byte   'V',11,10,30,20

; Level 4
        .byte   '*'
        .byte   'H',15,10,30,10
        .byte   'H',15,10,30,20
        .byte   'H',15,10,30,30
        .byte   'V',15,10,30,10

; Level 5
        .byte   '*'
        .byte   'V',14,10,30,10
        .byte   'V',14,10,30,20
        .byte   'V',14,10,30,30
        .byte   'H',14,10,30,20

; Level 6
        .byte   '*'
        .byte   'V',8,10,30,10
        .byte   'V',8,10,30,30
        .byte   'H',8,10,30,30
        .byte   'H',8,10,19,10
        .byte   'H',8,22,30,10

; Level 7
        .byte   '*'
        .byte   'V',1,10,30,10
        .byte   'V',1,10,30,30
        .byte   'H',1,10,25,20
        .byte   'H',1,15,30,10
        .byte   'H',1,15,30,30

; Level 8
        .byte   '*'
        .byte   'H',5,1,18,19
        .byte   'H',5,21,38,20

; Level 9
        .byte   '*'
        .byte   'V',14,10,30,5
        .byte   'V',14,10,30,10
        .byte   'V',14,10,30,15
        .byte   'V',14,10,30,20
        .byte   'V',14,10,30,25
        .byte   'V',14,10,30,30
        .byte   'V',14,10,30,35

; Level 10
        .byte   '*'
        .byte   'V',2,10,30,10
        .byte   'H',2,10,25,10
        .byte   'H',2,10,25,20
        .byte   'H',2,10,25,30
        .byte   'V',4,10,30,30
        .byte   'H',4,15,30,15
        .byte   'H',4,15,30,25

; Level 11
        .byte   '*'
        .byte   'H',13,10,30,10
        .byte   'H',13,10,30,30
        .byte   'V',13,10,30,10
        .byte   'V',13,10,30,30
        .byte   'V',0,19,20,10
        .byte   'V',0,20,21,30
        .byte   'V',13,10,30,20

; Level 12
        .byte   '*'
        .byte   'H',11,10,30,10
        .byte   'H',11,10,30,30
        .byte   'V',11,10,30,10
        .byte   'V',11,10,30,30
        .byte   'H',0,10,30,20
        .byte   'V',9,18,22,20

; Level 13
        .byte   '*'
        .byte   'H',7,13,19,7
        .byte   'H',7,25,31,7
        .byte   'H',7,7,13,13
        .byte   'H',7,19,25,13
        .byte   'H',7,7,13,19
        .byte   'H',7,25,31,19
        .byte   'H',7,19,31,25
        .byte   'H',7,13,25,31
        .byte   'V',7,8,13,7
        .byte   'V',7,7,13,19
        .byte   'V',7,7,19,31
        .byte   'V',7,19,25,13
        .byte   'V',7,19,25,19
        .byte   'V',7,25,31,7
        .byte   'V',7,25,31,31

; Level 14
        .byte   '*'
        .byte   'V',4,5,19,19
        .byte   'V',4,21,34,19
        .byte   'V',4,5,19,34
        .byte   'V',4,21,34,34
        .byte   'V',4,5,19,5
        .byte   'V',4,21,34,5
        .byte   'H',4,5,19,19
        .byte   'H',4,21,34,19
        .byte   'H',4,5,19,34
        .byte   'H',4,21,34,34
        .byte   'H',4,5,19,5
        .byte   'H',4,21,34,5
        .byte   'H',0,17,23,10
        .byte   'H',0,17,23,30
        .byte   'V',0,17,23,10
        .byte   'V',0,17,23,30

; Level 15
        .byte   '*'
        .byte   'H',7,1,18,18
        .byte   'V',7,1,8,18
        .byte   'V',7,11,18,18
        .byte   'H',7,21,38,21
        .byte   'V',7,21,28,21
        .byte   'V',7,31,38,21

; Level 16
        .byte   '*'
        .byte   'H',1,1,38,19
        .byte   'V',1,1,38,19
        .byte   'H',0,17,21,19
        .byte   'V',0,17,21,19

; Level 17
        .byte   '*'
        .byte   'H',14,1,18,18
        .byte   'V',14,1,18,21
        .byte   'H',14,21,38,21
        .byte   'V',14,21,38,18

; Level 18
        .byte   '*'
        .byte   'H',8,1,8,19
        .byte   'H',8,10,28,19
        .byte   'H',8,30,38,19
        .byte   'V',8,1,8,19
        .byte   'V',8,10,28,19
        .byte   'V',8,30,38,19

; Level 19
        .byte   '*'
        .byte   'H',11,5,34,5
        .byte   'H',11,5,34,34
        .byte   'H',2,10,29,10
        .byte   'H',2,10,29,29
        .byte   'V',11,5,34,5
        .byte   'V',11,5,34,34
        .byte   'V',2,10,29,10
        .byte   'V',2,10,29,29
        .byte   'H',0,1,38,20
        .byte   'V',0,1,38,20

; Level 20
        .byte   '*'
        .byte   'H',6,6,10,5
        .byte   'H',6,15,25,5
        .byte   'H',6,30,35,5
        .byte   'H',6,15,20,10
        .byte   'H',6,10,15,15
        .byte   'H',6,30,35,15
        .byte   'H',6,15,30,20
        .byte   'H',6,10,15,25
        .byte   'H',6,20,30,25
        .byte   'H',6,20,30,30
        .byte   'H',6,15,25,35
        .byte   'H',6,30,35,35
        .byte   'V',6,10,20,5
        .byte   'V',6,25,35,5
        .byte   'V',6,5,10,10
        .byte   'V',6,15,25,10
        .byte   'V',6,30,35,10
        .byte   'V',6,30,35,15
        .byte   'V',6,10,15,20
        .byte   'V',6,5,10,25
        .byte   'V',6,15,20,25
        .byte   'V',6,5,10,30
        .byte   'V',6,30,35,30
        .byte   'V',6,10,20,35
        .byte   'V',6,25,30,35

; Level 21
        .byte   '*'
        .byte   'H',3,5,18,5
        .byte   'H',3,21,34,5
        .byte   'V',3,5,34,5
        .byte   'V',3,5,34,34
        .byte   'H',3,5,18,34
        .byte   'H',3,21,34,34
        .byte   'H',3,10,29,29
        .byte   'H',3,10,29,10
        .byte   'V',3,10,29,10
        .byte   'V',3,10,29,29
        .byte   'V',0,19,20,29

; Level 22
        .byte   '*'
        .byte   'H',9,12,28,10
        .byte   'H',9,10,30,20
        .byte   'H',9,12,28,30
        .byte   'V',9,12,28,10
        .byte   'V',9,10,30,20
        .byte   'V',9,12,28,30
        .byte   'H',0,19,21,20
        .byte   'V',0,19,21,20

; Level 23
        .byte   '*'
        .byte   'V',15,1,8,18
        .byte   'V',15,11,38,18
        .byte   'V',15,1,28,21
        .byte   'V',15,31,38,21

; Level 24
        .byte   '*'
        .byte   'H',1,5,34,2
        .byte   'H',2,5,34,4
        .byte   'H',3,5,34,6
        .byte   'H',4,5,34,8
        .byte   'H',5,5,34,10
        .byte   'H',6,5,34,12
        .byte   'H',7,5,34,14
        .byte   'H',8,5,34,16
        .byte   'H',9,5,34,37
        .byte   'H',10,5,34,35
        .byte   'H',11,5,34,33
        .byte   'H',12,5,34,31
        .byte   'H',13,5,34,29
        .byte   'H',14,5,34,27
        .byte   'H',15,5,34,25
        .byte   'H',8,5,34,23
        .byte   'V',8,16,23,19
        .byte   'V',8,16,23,21
        .byte   'V',0,1,38,20

; Level 25
        .byte   '*'
        .byte   'H',4,3,36,6
        .byte   'H',2,9,36,9
        .byte   'H',4,12,36,12
        .byte   'H',2,15,36,15
        .byte   'H',4,18,36,18
        .byte   'H',2,21,36,21
        .byte   'H',4,24,36,24
        .byte   'H',2,27,36,27
        .byte   'H',4,30,36,30
        .byte   'H',2,33,36,33
        .byte   'V',2,9,33,3
        .byte   'V',4,6,33,6
        .byte   'V',2,9,33,9
        .byte   'V',4,12,33,12
        .byte   'V',2,15,33,15
        .byte   'V',4,18,33,18
        .byte   'V',2,21,33,21
        .byte   'V',4,24,33,24
        .byte   'V',2,27,33,27
        .byte   'V',4,30,33,30

; Level 26
        .byte   '*'
        .byte   'H',9,2,19,19
        .byte   'H',9,2,8,10
        .byte   'H',9,11,19,10
        .byte   'V',9,10,13,8
        .byte   'V',9,10,13,11
        .byte   'H',2,21,37,19
        .byte   'H',2,21,28,10
        .byte   'H',2,31,37,10
        .byte   'V',2,7,10,28
        .byte   'V',2,7,10,31
        .byte   'V',9,10,19,2
        .byte   'V',9,10,19,19
        .byte   'V',2,10,19,21
        .byte   'V',2,10,19,37
        .byte   'H',5,2,19,21
        .byte   'H',5,2,8,30
        .byte   'H',5,11,19,30
        .byte   'V',5,30,33,8
        .byte   'V',5,30,33,11
        .byte   'V',5,21,30,2
        .byte   'V',5,21,30,19
        .byte   'H',6,21,37,21
        .byte   'V',6,21,30,21
        .byte   'V',6,21,30,37
        .byte   'H',6,21,28,30
        .byte   'H',6,31,37,30
        .byte   'V',6,27,30,28
        .byte   'V',6,27,30,31

; Level 27
        .byte   '*'
        .byte   'H',6,1,38,19
        .byte   'H',6,1,38,9
        .byte   'H',6,1,38,29
        .byte   'V',6,1,38,19
        .byte   'V',6,1,38,9
        .byte   'V',6,1,38,29
        .byte   'V',0,1,38,4
        .byte   'V',0,1,38,14
        .byte   'V',0,1,38,24
        .byte   'V',0,1,38,34
        .byte   'H',0,1,38,4
        .byte   'H',0,1,38,14
        .byte   'H',0,1,38,24
        .byte   'H',0,1,38,34

; Level 28
        .byte   '*'
        .byte   'V',6,1,38,19
        .byte   'V',6,1,38,15
        .byte   'V',6,1,38,23
        .byte   'H',0,15,23,18
        .byte   'H',0,15,23,22
        .byte   'V',6,2,37,17
        .byte   'V',6,2,37,21
        .byte   'H',6,15,23,19
        .byte   'H',6,15,23,21
        .byte   'H',0,15,23,20

; Level 29
        .byte   '*'
        .byte   'H',2,1,38,19
        .byte   'H',2,1,38,9
        .byte   'H',2,1,38,29
        .byte   'V',2,1,38,19
        .byte   'V',2,1,38,9
        .byte   'V',2,1,38,29
        .byte   'V',0,1,38,4
        .byte   'V',0,1,38,34
        .byte   'H',0,1,38,4
        .byte   'H',0,1,38,14
        .byte   'H',0,1,38,24
        .byte   'H',0,1,38,34

; End marker of the last level
        .byte   '*'
        .byte   'E'                     ; end of data
        .res    191,0
