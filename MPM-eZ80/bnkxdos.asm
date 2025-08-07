;		title	MP/M II V2.1 Banked XDOS
;		name	BnkXdos

;			BRUCE JONES JUNE 1, 1986

;	Function 152	Parse Filename

;	Enter:	IY -> PFCB	A = MemSeg (Bank)

;	Return:	parsed file control block


;	BC ->.(.Filename,.Fcb)
;	Filename = [d:] File [.Type] [;Password

;	0	Drive, 0 = default, 1 = A etc
;	 1-8	File, converted to upper case and padded with blanks
;	 9-11	Type, converted to upper case and padded with blanks
;	12-15	set to zero
;	16-23	Password, converted to upper case and padded with blanks
;	24-25	address of password field in Filename
;	26	length of password (0-8)

;	Upon return, HL = FFFF if Filename is invalid, otherwise ...
;		     HL = 0000 if the delimiter following Filename is 00 or ^M, otherwise ..
;		     HL = address of the delimiter following Filename


;	re-written in 24-bit address mode

;	This function no longer requires or uses MxProc queue and the convoluted code to go to BNKXDOS. BNKXDOS is now rewritten in ADL mode.
;	No more copying back and forth. BNKXDOS does its processing directly in the requesting process' Bank from the System Bank

	include		"OSequates.inc"

	public		BNKXDOSbase,ParseFileName.ADL

	segment		System_Bank
	.assume		ADL = 1

BNKXDOSbase:
ParseFileName.ADL:
		CALL		GoParseIt
		RET.L


Entered_PFCB.24	ds		3
FLNAME.24	ds		3
PCB.24		ds		3


GoParseIt:	DI
		LD		HL,000000
		PUSH		HL
		PUSH		HL
		PUSH		HL			;PUSH three words of 000000 on the stack

		LD		(Entered_PFCB.24),IY

		LD		A,MB
		LD		(Entered_PFCB.24 +2),A

		LD		HL,(Entered_PFCB.24)	;HL = 24 bit address PFNCB

		LD		DE,(HL)
		LD		(FLNAME.24),DE		;pick up the 16 bit address of the ACII string into DE

		LD		(FLNAME.24 +2),A
		LD		DE,(FLNAME.24)

		INC		HL
		INC		HL
		LD		HL,(HL)			;pick up the address of the FCB to build

		LD		(PCB.24),HL
		LD		(PCB.24 +2),A
		LD		HL,(PCB.24)


;	HL -> FCB	36 bytes
;	DE -> FLNAME	128 bytes

;	... and each of these pointers must have the Upperbyte set

		CALL	Deblank				;get past initial tabs or spaces

		CALL	Delim				;pass delimiters, if zero just dELIMITER

		JR	NZ,Parse1			;if not zero we have drive code

		LD	A,C				;recover character
		OR	A				;is it a null ?
		JP	NZ,Parse9			;if not may be some error

		LD	(HL),A				;update buffer
		JR	Parse3


;	go from drive field

Parse1:		LD	B,A				;save character
		INC	DE				;get next char
		LD	A,(DE)
		CP	':'				;drive delimiter ?
		JR	NZ,Parse2			;set$a$null

		LD	A,B				;recover character
		SUB	'A'
		JR	C,Parse9

		CP	16				;past drive 'p'?
		JR	NC,Parse9

		INC	A				;set default drive for sure
		LD	(HL),A				;into buffer
		INC	DE				;advance to next input
		CALL	Delim				;test delimiters
		JR	NZ,Parse3			;q$out$name

		CP	'.'				;extension delimiter ?
		JR	Z,Parse9

		CP	':'
		JR	Z,Parse9

		CP	';'
		JR	Z,Parse9
		JR	Parse3


;	SET$A$NULL:

Parse2:		DEC	DE
		LD	(HL),0


;	'?' out the name field

Parse3:		LD	B,8
		CALL	SetFld				;fill$in$name

		LD	B,3
		CP	'.'
		JR	Z,Parse4			;q$out$extension

		CALL	PadFld				;space$it$out

		JR	Parse5


;	Q$OUT$EXTENSION: 

Parse4:		INC	DE
		CALL	SetFld

Parse5:		LD	B,4

Parse6:		INC	HL
		LD	(HL),00
		DJNZ	Parse6

		LD	B,8
		CP	';'
		JR	Z,Parse7

		CALL	PadFld

		JR	Parse8


Parse7:		INC	DE
		CALL	PwFld

Parse8:		PUSH	DE
		CALL	Deblank

		CALL	Delim

		JR	NZ,Parse81

		INC	SP
		INC	SP
		INC	SP

		JR	Parse82




Parse81:	POP	DE

Parse82:	LD	A,C
		OR	A
		POP	BC
		LD	A,C
		POP	BC
		INC	HL
	;	LD	(HL),C
		INC	HL
	;	LD	(HL),B
		LD	(HL),BC

		INC	HL
		LD	(HL),A
		POP	BC
		EX	DE,HL
		RET	NZ

		LD	HL,00
		RET


;	may be error

Parse9:		POP	HL
		POP	HL
		LD	HL,-1
		POP	BC
		POP	BC
		LD	A,B
		OR	C
		RET	Z

		PUSH	BC
		RET



;	fill in name

SetFld:		CALL	Delim

		JR	Z,PadFld

		INC	HL
		CP	'*'
		JR	NZ,SetFld1

		LD	(HL),'?'
		DJNZ	SetFld

		JR	SetFld2


SetFld1:	LD	(HL),A
		DEC	B

SetFld2:	INC	DE
		JR	NZ,SetFld

SetFld3:	CALL	Delim

		RET	Z

		POP	HL
		JR	Parse9


PwFld:		CALL	Delim

		JR	Z,PadFld

		INC	SP
		INC	SP
		INC	SP

		INC	SP
		INC	SP
		INC	SP

		INC	SP
		INC	SP
		INC	SP

		PUSH	DE
		PUSH	HL
		LD	L,00
		EX	(SP),HL

		DEC	SP
		DEC	SP
		DEC	SP

PwFld1:		INC	SP
		INC	SP
		INC	SP

		EX	(SP),HL
		INC	L
		EX	(SP),HL

		DEC	SP
		DEC	SP
		DEC	SP

		INC	HL
		LD	(HL),A
		INC	DE
		DJNZ	SetFld3

		CALL	Delim

		JR	NZ,PwFld1


;	space it out

PadFld:		INC	HL
		LD	(HL),' '
		DJNZ	PadFld

		RET


;	since this subroutine is CALLed only from within BNKXDOS it doesn't use or need suffixed returns
;	pass delimiters

Delim:		LD	A,(DE)			;get next command byte
		LD	C,A			;save it
		OR	A			;check if null
		RET	Z

		LD	C,00
		CP	'M' -64
		RET	Z

		LD	C,A
		CP	'	'
		RET	Z

		CP	' '
		JR	C,Delim2			;not$legal
		RET	Z

		CP	'.'
		RET	Z

		CP	':'
		RET	Z

		CP	';'
		RET	Z

		CP	'='
		RET	Z

		CP	','
		RET	Z

		CP	'/'
		RET	Z

		CP	'['
		RET	Z

		CP	']'
		RET	Z

		CP	'<'
		RET	Z

		CP	'>'
		RET	Z

		CP	'a'
		RET	C

		CP	'{'
		JR	NC,Delim1		;ok$mask

;		AND	5Fh

		RES	5,A

Delim1:		;AND	7Fh

		RES	7,A
		RET


;	NOT$LEGAL:

Delim2:		POP	HL
		JP	Parse9


;	skip tabs and spaces

Deblank:	LD	A,(DE)
		CP	' '
		JR	Z,Deblank1

		CP	'	'
;		JR	Z,Deblank1

;		RET

		RET	NZ


;	advance in buffer

Deblank1:	INC	DE
		JR	Deblank

