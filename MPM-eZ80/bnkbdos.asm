	title	MP/M II V2.1 Banked BDOS

;L0108	EQU	L0000+0108H	;STANDARD FUNCTION OFFSET
DELDAT	EQU	0E5h	;MPM DELETE CHAR
nfuncs	equ	39

	nolist
	include		OSequates.inc
	list

	external	ReadyListRoot,CommonDma,SystemData,DirBuf,UserMemSeg,ExtReboot,SectorTranslate,DsplyNm,ConoutX	
	public		XremoveFiles,BNKBDOSbase,BnkBdosInit

	section		System_Bank


; POINTERS TO EXTERNAL WORK AREAS AND DATA

RESBDOS$DMA		dw	DirBuf		;RESBDOS CURRENT DMA VALUE


;             INITIALIZATION OF BNKBDOS
;	NOW INITIALIZE THE FILE LOCK LIST

	.assume		ADL = 1

BNKBDOSbase:
BnkBdosInit:	LD		DE,NumOfListItems -1 & %FFFF
		LD		HL,LockListBase	& %FFFF
		LD		BC,10			;10 bytes

FREE$BASE$INIT:	PUSH		DE			;save count

		LD		D,H
		LD		E,L			;DE now gets lock free base

		ADD.S		HL,BC			;HL goes in 10 bytes
		EX		DE,HL			;HL has base, DE has next index in now lock free area

		LD.S		(HL),DE			;gets initialized
		INC		HL

		EX		DE,HL				;HL has next index in, DE has base +

		POP		DE				;count restored to DE
		DEC		DE				;update it
		LD		A,D				;get into A
		OR		E				;test with low
		JR		NZ,FREE$BASE$INIT		;if not finished continue to INIT

		LD.S		(HL),A				;now set end to 0000
		DEC		HL
		LD.S		(HL),A
		RET.L					;bnkbdos initialization all done



	comment	"
		LD		DE,NumOfListItems -1
		LD		HL,LockListBase & %FFFF	;& %FFFF

	;PUSH	DE		;SAVE # LIST ITEMS
	;LD	E,(HL)
	;INC	HL
	;LD	D,(HL)
	;EX	DE,HL
	;LD	(Lock_List_Pointer & %FFFF),HL	;SAVE LOCK BASE
	;POP	DE			;RECOVER # LIST ITEMS
	;DEC	DE			;PRESET
	LD	BC,10			;10 bytes

FREE$BASE$INIT:

	PUSH	DE	;SAVE COUNT
	LD	D,H	;DE NOW GETS..
	LD	E,L	;LOCK FREE BASE

	ADD.S	HL,BC	;HL GOES IN 10 BYTES
	EX	DE,HL	;HL HAS BASE, DE HAS NEXT INDEX IN

	LD	(HL),E	;NOW LOCK FREE AREA
	INC	HL	;GETS
	LD	(HL),D	;INITIALIZED

	EX	DE,HL	;HL HAS NEXT INDEX IN, DE HAS BASE

	POP	DE	;COUNT RESTORED TO DE
	DEC	DE	;UPDATE IT
	LD	A,D	;GET INTO ACC
	OR	E	;TEST WITH LOW
	JR	NZ,FREE$BASE$INIT	;IF NOT FINISHED CONTINUE TO INIT

	LD.S	(HL),A	;NOW SET END TO 0000H
	DEC	HL
	LD.S	(HL),A
	RET.L	;BNKBDOS INITIALIZATION ALL DONE
	"

;	BNKBDOS ENTRY

	public	BNKBDOSentry
	.assume		ADL = 0


;	CALLed only from ResBDOS.
;	Arrive with IX-> ReadyListRoot


BNKBDOSentry:
		PUSH		DE				;SAVE FCB OR POINTER
		PUSH		BC				;SAVE BDOS FCN
		LD		HL,Deleted_Files_Flag & %FFFF	;POINT TO BDOS FLAG Deleted_Files_Flag
		DI					;HOLD SYSTEM !
		LD		A,(HL)			;GET FLAG
		OR		A			;TEST IT
		LD		(HL),00
		EI					;BACK TO NORMAL

		PUSH		IX
		CALL		NZ,Delete$Files & %FFFF		;DO SOME CHECKS
		POP		IX

		LD		(Process_Descriptor_Adr & %FFFF),IX	;SAVE PROCESS ADDRESS
		LD		BC,(IX +PD_DMA)
		LD		(DMAadrToUse & %FFFF),BC
		CALL.IL		SetDMAaddress		;XIOS MUST GET DMA FOR DISK I/O

		LD		A,(IX +PD_Drive_User)
		RRCA					;GET DISK DRIVE
		RRCA
		RRCA
		RRCA
		AND		A,0Fh			;MASK FOR IT
		LD		(Current_Selected_Disk & %FFFF),A	;SAVE IT

		LD		A,0Fh
		AND		A,(IX +PD_Drive_User)
		LD		(Current_User_Nmbr & %FFFF),A

		LD		HL,(IX +PD_Dir_Count)
		LD		(Directory_Counter & %FFFF),HL

		LD		A,(IX +PD_Search_Length)
		LD 		(Search_Length & %FFFF),A

		LD		A,(IX +PD_MultiSec_Count)
		LD		(MultiSector_Count & %FFFF),A	;SAVE LOCAL MULTI SECTOR CNT

		LD		A,(IX +PD_PD_count)
		AND		A,0Fh
		CP		A,(IX +PD_PD_count)
		JR		Z,BDOS$READY		;IF 0 skip the next

		ADD		A,16
		LD		(IX +PD_PD_count),A	;AND UPDATE PD VALUE

BDOS$READY:	LD		(PD_MultiSector_Count & %FFFF),A

		POP		BC			;RECOVER BDOS FCN
		POP		DE			;RECOVER FCB

		CALL		DO$BDOS$FCN & %FFFF	;DO THE BDOS OPERATION

	;	LD		IX,(ReadyListRoot & %FFFF)
		LD		DE,(Directory_Counter & %FFFF)	;ACTIVE DCNT
		LD		(IX +PD_Dir_Count),DE

		LD		A,(Search_Length & %FFFF)
		LD		(IX +PD_Search_Length),A
		RET					;BDOS FUNCTION DONE, HL = ENDING STATUS


;	ROUTINE TO EXECUTE BDOS FUNCTION AFTER INITIALIZING FLAGS

DO$BDOS$FCN:
	LD	(FCB_Pointer & %FFFF),DE	;SAVE FCB

	LD	A,E
	LD	(Low_Info_Flag & %FFFF),A

	LD	HL,0000
	LD	(Address_Returned & %FFFF),HL
	LD	(File_Reselection_Flag & %FFFF),HL
	LD	(Compute_FCB_CkSum_Flag & %FFFF),HL
	LD	(Make_And_Srch_XFCB_Flg & %FFFF),HL

	LD	(EntrySP & %FFFF),SP	;SAVE IT

	LD	HL,EXITOUT & %FFFF	;EXIT BDOS ROUTINE
	PUSH	HL	;MAKE IT A RETURN

	LD	A,C	;GET BDOS FCN
	LD	(FCN$SAVE & %FFFF),A	;SAVE IT

	LD	C,E
	LD	B,D
	CP	nfuncs +12	;TEST FOR FUNCTION RANGE
	JR	NC,L0110	;BRANCH IF EXTENED FUNCTION

	LD	HL,DiskF -24 & %FFFF	;ELSE USE STANDARD FUNCTION OFFSET
	JR	GENERAL$PCHL

L0110:	LD	HL,XdiskF -200 & %FFFF	;USE EXTENDED FUNCTION OFFSET

GENERAL$PCHL:
	LD	E,A	;E HAS BASIC INDE
	LD	D,0	;ZERO D
	ADD	HL,DE	;HL ADDED TO INDEX
	ADD	HL,DE	;AGAIN FOR WORD
		LD		DE,(FCB_Pointer & %FFFF)	;DE GETS FCB
		LD		HL,(HL)
		JP		(HL)	;GO DO IT

;	ALL BDOS FUNCTIONS ARE VECTORED from table

DiskF:
FCNTAB:	dw	GETVER			;return vers num
	dw	RESET			;reset disk system
	dw	LOGIN			;select disk
	dw	OPEN			;open file
	dw	CLOSE			;close file
	dw	SEAR1			;search for first
	dw	SEARN			;search for nrxt
	dw	DELETE			;delete file
	dw	READ			;read sequential
	dw	WRITE			;write sequential
	dw	CREATE			;make file
	dw	RENAME			;rename file
	dw	GLOGIN			;return login vector
	dw	GETDRV			;return current disk
	dw	DMASET			;set dma address
	dw	GALLOC			;get address (alloc)
	dw	MAKRO			;write protect disk
	dw	GROVEC			;get r/o vector
	dw	SETATT			;set file attributes
	dw	GETPAR			;31 get address (disk parms)
	dw	MODUSR			;32 set/get user code
	dw	REDRND			;33 read random
	dw	WRTRND			;34 write random
	dw	FILSIZ			;35 compute file size
	dw	SETRND			;36 set random record
	dw	RESDRV			;37 reset drive
	dw	ACCDRV			;38 access drive
	dw	FREDRV			;39 free drive
	dw	WRITE$RAN$ZERO$FILL	;40 write ran/0 fill
	dw	NULL$FUNCTION		;41 test/write record
	dw	LOCK$RECORD		;42 lock record
	dw	UNLOCK$RECORD		;43 unlock record
	dw	SET$MULTI$SECTOR$CNT	;44 set multi sector count
	dw	SET$ERROR$MODE		;45 set bdos error mode
	dw	GET$DISK$FREE$SPACE	;46 get disk free space
	dw	NULL$FUNCTION		;47 chain to program	;null here because RESBDOS performs this
	dw	FLUSH			;47 flush buffers
	dw	NULL$FUNCTION
	dw	DirectXIOScall		;50 direct XIOS access (as in CPM Plus)


XdiskF:	dw	SET$DIR$LABEL		;100 set dir label
	dw	RETURN$DIR$LABEL	;101 return dir label
	dw	READ$XFCB		;102 read file xfcb
	dw	WRITE$XFCB		;103 write file xfcb
	dw	SET$DATE$TIME		;104 set date/time
	dw	GET$DATE$TIME		;105 get date/time
	dw	SET$DEFAULT$PASSWORD	;106 set def password
	dw	RETURN$SER$NUMBER	;107 return serial number

PerErr:	dw	PRINT$BAD$SECTOR
	dw	PRINT$DRIVE$RO
	dw	PRINT$SOME$FILE$ERROR
	dw	PRINT$BAD$SELECT



;	DISK AND FILE MESSAGE ROUTNES

PRINT$BAD$SECTOR:
	LD	HL,BAD$SECTOR$MESSAGE & %FFFF
	JR	PRINT$BDOS$ERRORS


PRINT$BAD$SELECT:
	LD	HL,SELECT$ERROR$MESSAGE & %FFFF
	JR	PRINT$BDOS$ERRORS


PRINT$DRIVE$RO:
	LD	HL,READ$ONLY$MESSAGE & %FFFF
	JR	PRINT$BDOS$ERRORS


PRINT$SOME$FILE$ERROR:
	LD	HL,FILE$MESSAGE & %FFFF		;drop through and wait for console


;	ROUTINE TO PRINT BDOS ERRORS ON SCREEN

	external	GetProcessCRlf,GetProcessMsg	;in ResBDOS.both initialize IX -> ReadyListRoot

PRINT$BDOS$ERRORS:
	PUSH	HL			;SAVE MESSAGE ADDRESS on the stack
;	CALL	RLR##			;GET READY ROOT
;	LD	HL,(ReadyListRoot & %FFFF)
;	LD	DE,0Eh				;GET CONSOLE FIELD
;	ADD	HL,DE
;	LD	D,(HL)

	LD		D,(IX +PD_List_Console)	;needs research ... D gets destroyed soon

	CALL	GetProcessCRlf & %FFFF		;PRINT CR,LF ON SCREEN -new line

	LD	A,(Current_Selected_Disk & %FFFF)		;GET THIS DRIVE
	ADD	A,'A'				;MAKE ASCII
	LD	(ASCII$DRIVE & %FFFF & %FFFF),A	;INTO MESSAGE
	LD	BC,BDOS$ERROR$HEADER & %FFFF	;POINT TO ERROR MESSAGE HEADER
	CALL	GetProcessMsg & %FFFF		;PRINT IT

	POP	BC				;RECOVER SAVED MESSAGE ADDRESS
	CALL	GetProcessMsg & %FFFF		;PRINT IT

	LD	A,(FCN$SAVE & %FFFF)		;GET BDOS FCN 


;	SET BDOS FUNCTION INTO MESSAGE, ASCII FORMAT

	LD	B,'0'
	LD	HL,FCN$DISPLAY & %FFFF	;	FUNCTION DISPLAY
	CP	A,100
	JR	C,MAKE$TENS			;BRANCH IF LESS

	LD	(HL),'1'			;WE HAVE FCN 100 & UP
	INC	HL				;POINT NEXT
	SUB	A,100

MAKE$TENS:
	SUB	A,10
	JR	C,$F				;IF LESS BRANCH

	INC	B				;B IS NOW ASCII 1
	JR	MAKE$TENS			;MAKE 1'S


$$:	LD	(HL),B				;NEXT MESSAGE LOCAION
	INC	HL
	ADD	A,':'
	LD	(HL),A
	INC	HL
	LD	(HL),' '
	LD	HL,NON$FILE$END & %FFFF
	LD	(HL),00				;ASSUME WE HAVE A NON-FILE ERROR
	LD	A,(File_Reselection_Flag & %FFFF)	;GET FILE OP. FLAG
	OR	A				;TEST IT
	JR	Z,SHOW$ERROR$MESSAGE		;IF NOT A FILE OP. BRANCH

	LD	(HL),' '			;ELSE GET FILE NAME IN MESSAGE
	PUSH	DE
	LD	HL,(FCB_Pointer & %FFFF)		;GET FILE FCB
	INC	HL				;START AT NAME
	EX	DE,HL				;TO DE
	LD	HL,ACTIVE$FILE & %FFFF		;ACTIVE FILE

		LD		A,B
		LD		BC,8			;PRIMARY NAME SIZE
		EX		DE,HL
		LDIR
		EX		DE,HL
		LD		B,A			;in case B was of value

	LD	(HL),'.'			; A .
	INC	HL				;NEXT SPOT
		LD		A,B
		LD		BC,3			;FILE EXTENSION LENGTH
		EX		DE,HL
		LDIR
		EX		DE,HL
		LD		B,A			;in case B was of values

	POP	DE


SHOW$ERROR$MESSAGE:
	CALL	GetProcessCRlf & %FFFF	;PRINT CR,LF ON SCREEN
	LD	BC,BDOS$FUNCTION$HEADER	 & %FFFF;SHOW A BDOS FUNCTION TO USER
	CALL	GetProcessMsg & %FFFF	;BY PRINTING IT NOW
;	CALL	XgetMemSeg & %FFFF	;GET MEMORY INDEX
	LD	A,(UserMemSeg & %FFFF)

	OR	A,A			;SEE IF MP/M-80
	JP	Z,NON$ABORT$ERROR$EXIT & %FFFF	;IF SO BRANCH
	INC	A			;SEE IF SYSTEM ATTRIB
	JP	Z,NON$ABORT$ERROR$EXIT & %FFFF	;IF SO BRANCH
;	LD	DE,0Bh			;INDEX TO EXTENDED ERROR FLAG
;	CALL	TEST$ANY$PD$FLAG & %FFFF	;TEST IT
	BIT		7,(IX +PD_name_5)
	JP	NZ,NON$ABORT$ERROR$EXIT & %FFFF	;IF SET DO NOT PRINT NEXT
	JP	ExtReboot & %FFFF		;SEE IF WE ABORT THIS PROCESS


ERROR$MESSAGE$TABLE:

			dw		xe3,xe4,xe5,xe6,xe7,xe8,xe9,xe10,xe11

;	LOGICAL ERROR MESSAGE TABLE

xe3:			db		'File Opened in Read/Only Mode',0
xe4:			db		00
xe5:			db		'File Currently Open',0
xe6:			db		'Close Checksum Error',0
xe7:			db		'Password Error',0
xe8:			db		'File Already Exists',0
xe9:			db		'Illegal ? in FCB',0
xe10:			db		'Open File Limit Exceeded',0
xe11:			db		'No Room in System Lock List',0

BDOS$FUNCTION$HEADER:	db		'Bdos Function: '

FCN$DISPLAY:		db		'   '
NON$FILE$END:		db		'  '

L02F8:			db		'File: '

ACTIVE$FILE:		ds		12
			db		00

FCN$SAVE:		ds		1

BDOS$ERROR$HEADER:	db		'Bdos Err On '
ASCII$DRIVE:		db		' : ',0
BAD$SECTOR$MESSAGE:	db		'Bad Sector',0
SELECT$ERROR$MESSAGE:	db		'Select',0
FILE$MESSAGE:		db		'File '
READ$ONLY$MESSAGE:	db		'R/O',0


;	*	ALL BNKBDOS DISK AND FILE ROUTINES FOLLOW	*

;	SET OPERATION STATUS TO 1

Set_Lock_Return_to_1:	LD	A,1


;	STORE ACC AT OPERATION STATUS BYTE

SAVE$STATUS:	LD	(Address_Returned & %FFFF),A		;a.k.a. "aret"


;	EXIT POINT FOR NON-SUPPORTED FUNCTIONS

NULL$FUNCTION:	RET


	external	HomeDisk,SelectDisk,SetTrack,SetSector,SetDMAaddress,ReadDisk,WriteDisk,SectorTranslate	;in XDB.ASM
	external	ConsoleStatusADL, ConsoleInputADL, ConsoleOutputADL, ConOutStatusADL


;	this Function not included in MP/M 2.1 and is part of CP/M Plus
;	Enter with DE -> BIOS Paramter Block

DirectXIOScall:	PUSH		DE
		POP		IY

		LD		L,(IY +0)
		LD		H,03
		MLT		HL

		LD.LIL		DE,BIOStable -3
		ADD.LIL		HL,DE

		LD.LIL		HL,(HL)

		PUSH.L		HL			;onto SPL

		LD		D,(IY +1)
		LD		E,00
		PUSH		DE
		POP		AF

		LD		BC,(IY +2)
		LD		DE,(IY +4)
		LD		HL,(IY +6)
		POP.L		IY

		PUSH.L		IX
		CALL.IL		CallIY
		POP.L		IX
		RET

CallIY		JP		(IY)


BIOStable:	dw24		Stop			;WarmBoot
		dw24		ConsoleStatusADL	;CONST
		dw24		ConsoleInputADL		;CONIN
		dw24		Stop			;CONOUT
		dw24		Stop			;LIST
		dw24		Stop			;AUXOUT
		dw24		Stop			;AUXIN
		dw24		HomeDisk		;HOME
		dw24		SelectDisk		;SELDDSK
		dw24		SetTrack		;SETTRK
		dw24		SetSector		;SETSEC
		dw24		SetDMAaddress		;SETDMA
		dw24		ReadDisk		;READ
		dw24		WriteDisk		;WRITE
		dw24		Stop			;LISTST
		dw24		SectorTranslate		;SECTRN
		dw24		Stop			;CONOST
		dw24		Stop			;AUXIST
		dw24		Stop			;AUXOST
		dw24		Stop			;20
		dw24		Stop			;21
		dw24		Stop			;22
		dw24		Stop			;MULTIO
		dw24		NoFlush			;FLUSH
		dw24		Stop			;MOVE
		dw24		Stop			;SELMEM
		dw24		Stop			;SETBNK
		dw24		Stop			;XMOVE
		
Stop:		DI
		JR	$
		
NoFlush:	SUB	A,A
		RET.L


;	SMALL LOCAL STORAGE FOR BASIC BDOS OPERATIONS

EntrySP:		ds	2			;SAVED STACK POINTER
Current_User_Nmbr:	db	00			;ACTIVE USER #
FCB_Pointer:		ds	2			;SAVED FCB POINTER
Address_Returned:	ds	2			;STATUS AFTER OPERATION	address value to return




;	SET STANDARD ERROR RETURN CODES FOR FILE I/O	Error Message Handlers

SET$RO$DISK$ERROR:
	LD	B,2
	JR	FINISH$ERROR$CHECKS


SET$RO$FILE$ERROR:
	LD	B,3
	JR	FINISH$ERROR$CHECKS


SET$SELECT$ERROR:
	LD	B,4


;	ROUTINE TO SAVE ERROR CODE FOR FILE I/O IT THEN CHECKS BDOS ERROR MODE AND DETERMINES
;	IF CALLING PROCESS GETS EXTENED ERROR INFO OR IS SIMPLY ABORTED

FINISH$ERROR$CHECKS:
	LD	H,B
	LD	L,0FFh
	LD	(Address_Returned & %FFFF),HL
;	CALL	GET$EXTENDED$ERROR & %FFFF

	BIT		7,(IX +PD_name_4)

	JR	NZ,NON$ABORT$ERROR$EXIT

	LD	A,B					;ERROR CODE TO A
	LD	HL,PerErr -2 & %FFFF			;POINT TO ERROR MESSAGES
	JP	GENERAL$PCHL & %FFFF		;AND PRINT CORRECT ONE


NON$ABORT$ERROR$EXIT:
	LD	A,(Lock_Shell & %FFFF)
	OR	A
	JP	NZ,L1790 & %FFFF

	LD	A,(Sel_Err_Flag_F27_F31 & %FFFF)
	OR	A
	JP	NZ,SET$FCN$ERROR & %FFFF

	JP	EXITOUT & %FFFF



;	Routines used by shell andlock/unlock

;	Increment the RANDOM RECORD FIELDS

UPDATE$RANDOM$RECORD:CALL		RANDOM$RECORD$BASE & %FFFF	;GET BASE OF RANDOM RECORD FIELD
		INC		(HL)				;UPDATE LOWER
		RET		NZ				;RETURN IF NOT RESET

		INC		HL				;ELSE GET MID
		INC		(HL)				;UPDATE
		RET		NZ				;RETURN NO RESET

		INC		HL				;ELSE GET HI
		INC		(HL)				;UPDATE
		RET


;	ROUTINE TO GET RAN RECORD MOVED TO LOCAL STORAGE

Ran_Rec_To_Local:CALL		SET$RAN$RECORD$POINTERS & %FFFF	;save$rr


;	ROUTINE TO MOVE 3 BYTES FROM DE TO HL

;Move3bytes:	;LD		C,3				;save$rr1 3 BYTES IN RANDOM RECORD CNT
		;JR		MOVE

Move3bytes:	LD		A,B
		LD		BC,3
		EX		DE,HL
		LDIR
		EX		DE,HL
		LD		B,A			;in case B was of values
		RET


;	ROUTINE TO GET RAN RECORD BASE IN HL, AND LOCAL RAN RECORD STORAGE IN DE

SET$RAN$RECORD$POINTERS: CALL		RANDOM$RECORD$BASE & %FFFF
			LD		DE,RandomRecordSave & %FFFF
			RET


;	ROUTINE TO FILL RANDOM RECORD FROM LOCAL STORAGE

RANDOM$RECORD$FILL:	CALL		SET$RAN$RECORD$POINTERS & %FFFF
			JR		Move3bytes



;	COMPARE STRINGS POINTED TO BY HL AND DE FOR C BYTES

COMPARE$STRINGS:	LD		A,(DE)				;GET BYTE AT DE
			CP		A,(HL)				;TEST WITH THAT AT HL
			RET		NZ				;SHOW NOT EQUAL

			INC		HL				;ELSE POINT NEXT
			INC		DE				;DE TOO
			DEC		C				;UPDATE COUNTER
			RET		Z				;RETURN IF DONE (&/OR =)
			JR		COMPARE$STRINGS


;	SELECT THE ACTIVE DRIVE VIA THE XIOS, TEST FOR SELECT ERROR ON GOOD SELECT SET UP DPH AND DPB DATA
;	select the disk drive given by curdsk, and fill the base addresses curtrka - alloca, then fill
;	the values of the disk parameter block

Select_Disk:	LD		A,0FFh				;SET WORKING DRIVE BAD
		LD		(Current_Disk & %FFFF),A		;HERE FOR NOW
		LD		A,(Current_Selected_Disk & %FFFF)		;GET ACTIVE DRIVE
		LD		C,A
		CALL.IL		SelectDisk			;HAVE XIOS GET DRIVE

		LD		A,H				;TEST SELECT ERROR
		OR		L				;NOW
		RET		Z				;RETURN IF BAD SELECT

;	DRIVE IS OK SO SET UP DPH AND DPB DATA

		LD		E,(HL)				;ELSE HL HAS DPH, LOW XLT TO E
		INC		HL				;NEXT
		LD		D,(HL)				;HI XLT TO D

		INC		HL				;SCRATCH AREA 1
		LD		(CurDirMaxValue & %FFFF),HL		;SAVE DPH SCRATCH AREA 1

		INC		HL				;NEXT
		INC		HL				;SCRATCH AREA 2
		LD		(CurTrackAddress & %FFFF),HL		;SAVE DPH SCRATCH AREA 2

		INC		HL				;NEXT
		INC		HL				;SCRATCH AREA 3
		LD		(CurRecordAddress & %FFFF),HL

		INC		HL				;NEXT
		INC		HL				;DIR BUFFER
		INC		HL				;NEXT = HIGH DIR BUFFER POINTER
		LD		(CurDrvLabelByteAdr & %FFFF),HL	;SAVE LOCATION OF DIR LABEL FLAG

		INC		HL				;NEXT = DPB POINTER

;	EX	DE,HL	;DE = DPB PTR ADDR. HL = XLT
;	LD	(Sec_Translate_Address),HL
;	LD	HL,DPB	;SAVE AREA FOR DPB,CSV,ALV PTRS
;	LD	C,6
;	CALL	MOVE
		LD		(Sec_Translate_Address & %FFFF),DE
		LD		DE,CurDPBaddress & %FFFF
		LD		BC,6
		LDIR

		LD		HL,(CurDPBaddress & %FFFF)		;PICK UP DPB POINTER
		LD		DE,SectorsPerTrack & %FFFF		;DPB SAVE AREA 
		LD		BC,15
		LDIR
	;	EX		DE,HL				;flip it back in case this is expected

		LD		HL,(Max_Allocation_Number & %FFFF)		;GET DSM
		LD		A,H				;GET HI VALUE
		LD		HL,OneByte_Alloc_Blk_Flag & %FFFF		;POINT TO DSM FLAG
		LD		(HL),0FFh			;ASSUME <256 BLOCKS
		OR		A,A				;TEST IT
		JR		Z,$F				;IF <256 BRANCH

		LD		(HL),00				;ELSE SET >255 BLOCKS

$$:		LD		A,(Current_Selected_Disk & %FFFF)
		LD		(Current_Disk & %FFFF),A
		INC		A				;MAKE IT AUTO SELECT DRIVE
		RET 						;select disk function ok


;	HOME THE DRIVE AND CLEAR SCRATCH AREAS
;	move to home position, then offset to start of directory

Drv_To_Home:
		CALL.IL	HomeDisk			;DO HOME OPERATION IN XIOS
		XOR	A,A
		LD	HL,(CurTrackAddress & %FFFF)	;GET SCRATCH 2
		LD	(HL),A				;CLEAR IT
		INC	HL
		LD	(HL),A

		LD	HL,(CurRecordAddress & %FFFF)	;SAME WITH SCRATCH 3
		LD	(HL),A
		INC	HL
		LD	(HL),A
		INC	HL				;LOWER IN DIR
		LD	(HL),A
		LD	HL,0000
		LD	(Directory_Block_Index & %FFFF),HL
		RET


;	GET THE CURRENT DISK RECORD INTO B & DE

Pass_arecord:	LD	HL,Current_Actual_Rec & %FFFF	;POINT TO RECORD
;		LD	E,(HL)	;LOW TO E
;		INC	HL	;NEXT
;		LD	D,(HL)	;MID TO D
;		INC	HL	;NEXT
;		LD	B,(HL)	;HI TO B

		LD	DE,(HL)
		INC	HL
		INC	HL
		LD	B,(HL)
		RET


;	PHYSICAL DISK READ

Read_Sector:	LD	HL,Current_Actual_Rec & %FFFF	;POINT TO RECORD

		LD	DE,(HL)
		INC	HL
		INC	HL
		LD	B,(HL)

		PUSH		IX
		CALL.IL		ReadDisk		;HAVE XIOS DO READ
		POP		IX
		JR	PERCHK				;CHECK ANY ERORRS


;	PHYSICAL DISK WRITE

;write buffer and check condition
;write type (wrtype) is in register C
;wrtype = 0 => normal write operation
;wrtype = 1 => directory write operation
;wrtype = 2 => start of new block

Write_Sector:	LD	HL,Current_Actual_Rec & %FFFF	;POINT TO RECORD
		LD	DE,(HL)
		INC	HL
		INC	HL
		LD	B,(HL)
		LD	A,(Removable_Drv_Type & %FFFF)	;GET WRITE TYPE
		OR	A,C				;SET ALL BITS
		LD	C,A				;UPDATE C
		PUSH	IX
		CALL.IL	WriteDisk			;HAVE XIOS DO IT
		POP	IX


;	TEST FOR ANY DISK I/O ERRORS

PERCHK:	OR	A,A	;TEST ANY ERROR
	RET	Z	;OK

	LD	B,A	;SET EROR IN B
	CP	A,3	;COMPARE TO 3
	JP	C,FINISH$ERROR$CHECKS & %FFFF	;BRANCH IF LESS

	LD	B,1	;SET B TO 1
	JP	FINISH$ERROR$CHECKS & %FFFF	;BRANCH


;	CALCULATE NEXT DIRECTORY SECTOR TO ACCESS
;	seek the record containing the current dir entry

SeekDirEntryRec:LD	DE,0FFFFh			;SET UP DE FOR MASKS
		LD	HL,(Directory_Block_Index & %FFFF);GET DIRECTORY BLOCK
		LD	A,H				;SET FOR TEST
		OR	A,L				;TEST
		JR	Z,$F				;BRANCH IF BLOCK IS 0

		LD	A,(Block_Mask & %FFFF)		;ELSE GET BLM
		LD	E,A
		XOR	A,A
		LD	D,A				;MASK = BLKMSK
		LD	A,(Block_Shift_Factor & %FFFF)	;GET BSH 
;		LD	C,A				;INTO C
		LD	B,A
		XOR	A,A				;CLEAR ACC

$$:		ADD	HL,HL				;MULTIPLY HL
		ADC	A,A				;CARRY TO ACC
		DJNZ	$B				;CALL	SPINBIT COMPUTE DIRECTORY SECTOR

		PUSH	HL				;SAVE DIRECTORY BLOCK LOCATION
		PUSH	AF				;SAVE ZEROED ACC AND CARRY
		LD	HL,(Directory_Counter & %FFFF)	;GET DIRECTORY Directory_Counter

		SRL	H				;LD	C,2	READY FOR SLIDING RIGHT 2 BITS
		RR	L				;CALL	SPINHL	GETS THE SECTOR NUMBER

		SRL	H				;SLIDING RIGHT 2 digits
		RR	L				;GETS THE SECTOR NUMBER

		LD	A,L				;SECTOR LOW  TO ACC
		AND	A,E				;AND WITH BLM
		LD	L,A				;PUT INTO L
		LD	A,H				;GET SECTOR HI
		AND	A,D				;AND WITH D
		LD	H,A				;SET INTO H
		POP	BC				;BC HAS PSW
		POP	DE				;DE HAS DIRECTORY BLOCK LOCAION

$$:		CP	A,A				;MAKE NEW RECORD NUMBER
		ADC	HL,DE				;B & DE = DE+HL	24-bit calculation
		EX	DE,HL				;CALL ADD$WORD
		JR	NC,NoCarry4

		INC	B				;carry spills over into B

NoCarry4:	LD	HL,Current_Actual_Rec & %FFFF	;POINT TO CURRENT RECORD
;	LD	(HL),E	;SET LOW FROM E
;	INC	HL	;POINT MID
;	LD	(HL),D	;SET IT FROM D
;	INC	HL	;POINT HI
;	LD	(HL),B	;SET IT FROM B

		LD	(HL),DE				;SET LOW FROM E
		INC	HL				;POINT MID
		INC	HL				;POINT HI
		LD	(HL),B				;SET IT FROM B

;	MAKE ANY DISK RECORD TO ACCESS
;	seek the track given by arecord (actual record)

SeekTrack:		LD	HL,(CurTrackAddress & %FFFF);PULL CURRENT TRACK ADDRESS
;	LD	C,(HL)	;GET LOW SCR1 TO C
;	INC	HL	;POINT NEXT
;	LD	B,(HL)	;GET HI SCR1 TO B
		LD	BC,(HL)	;SCR1 TO BC
		PUSH	BC	;SAVE TRACK

		LD	HL,(CurRecordAddress & %FFFF)	;PULL CURRENT SECTOR ADDRESS
;	LD	E,(HL)	;GET LOW TO E
;	INC	HL	;NEXT
;	LD	D,(HL)	;GET HI TO D
;	INC	HL	;NEXT
;	LD	B,(HL)	;GET SCR3 TO B	
		LD	DE,(HL)
		INC	HL
		INC	HL
		LD	B,(HL)	

		LD	HL,(Current_Actual_Rec & %FFFFD);HL HAS CURRENT RECORD LO & HI
		LD	A,(Current_Actual_Rec +2 & %FFFF);ACC HAS CUR. REC. HI
		LD	C,A				;C GETS HI RECORD


;NOW SET TRACK AND STARTING SECTOR NUMBER FOR DISK ACCESS  HL-DE

$$:		LD	A,L				;ACC GETS LO RECORD
		SUB	A,E				;SUBTRACT FROM SCR2 LO
		LD	A,H				;MID REC TO ACC
		SBC	A,D				;SUB W/ BORROW D
		LD	A,C				;HI REC INTO ACC
		SBC	A,B				;SUB W/ BORROW B

		PUSH	HL				;SAVE HL
		JR	NC,$F				;IF NO BORROW BRANCH

		LD	HL,(SectorsPerTrack & %FFFF)	;ELSE GET SECTORS/TRACK

		CP	A,A				;AND GO REMOVE THEM
		EX	DE,HL				;CALL SUBTRACT$WORD
		SBC	HL,DE				;B & DE = DE-HL 24-bit calculation

		EX	DE,HL
		JR	NC,NoCarry1			;IF NO CY

		DEC	B
	
NoCarry1:	POP	HL				;RECOVER HL
		EX	(SP),HL				;STACK<>HL (GET SAVED TRACK TO HL)
		DEC	HL				;COUNT DOWN 
		EX	(SP),HL				;STACK<>HL (UPDATED TRACK TO STACK)
		JR	$B				;DO NEXT


;	B,DE THE RECORD, PUSHED HL THE TRACK

$$:		LD	HL,(SectorsPerTrack & %FFFF)	;GET SECTORS PER TRACK

		CP	A,A				;CALL ADD$WORD ADD TO TRACK COUNT
		ADC	HL,DE				;B & DE = DE+HL	24-bit calculation

		EX	DE,HL
		JR	NC,NoCarry3

		INC	B				;carry spills over into B

NoCarry3:	POP	HL				;GET TRACK
		LD	A,L				;LOW TO ACC
		SUB	A,E				;UPDATE RECORD
		LD	A,H				;GET MID
		SBC	A,D				;UPDATE RECORD
		LD	A,C				;GET HI
		SBC	A,B				;UPDATE RECORD
		JR	C,$F				;BRANCH IF DONE HERE

		EX	(SP),HL				;GET STACKED TRACK
		INC	HL				;UPDATE IT
		EX	(SP),HL				;RE-STACK
		PUSH	HL				;STACK HL FOR CORRECT ENTRY
		JR	$B				;BACK TO START


;	POINT DISK TO RIGHT SPOT FOR ACCESS

$$:		EX	(SP),HL				;GET THAT STACKED TRACK
		PUSH	HL				;SAVE IT
		LD	HL,(SectorsPerTrack & %FFFF)	;GET SECTORS/TRACK
;		CALL	SUBTRACT$WORD & %FFFF		;REMOVE

		CP	A,A
		EX	DE,HL
		SBC	HL,DE				;B & DE = DE-HL 24-bit calculation
		EX	DE,HL
		JR	NC,NoCarry2				;IF NO CY

		DEC	B

NoCarry2:	POP	HL				;RECOVER TRACK
		PUSH	DE				;SAVE IT
		PUSH	BC				;ALL
		PUSH	HL				;ON STACK
		EX	DE,HL				;DE<>HL
		LD	HL,(Tracks_Offset_At_Begin & %FFFF);GET TRACK OFFSET
		ADD	HL,DE				;ADD IN DESIRED TRACK NUMBER
		LD	B,H				;PUT IN BC
		LD	C,L				;FOR NEXT CALL
		CALL.IL	SetTrack			;HAVE XIOS SET IT

		POP	DE				;RECOVER ENTRY TRACK
		LD	HL,(CurTrackAddress & %FFFF)	;GET POINTER TO CURRENT TRACK
;	LD	(HL),E	;AND PUT NEW TRACK
;	INC	HL	;BACK INTO
;	LD	(HL),D	;THE SCRATCH
		LD	(HL),DE				;AND PUT NEW TRACK BACK INTO

		POP	BC				;RECOVER CURRENT SECTOR HI
		POP	DE				;AND MID-LOW
		LD	HL,(CurRecordAddress & %FFFF)	;GET POINTER TO SCRATCH
;		LD	(HL),E				;AND SET IN THE
;		INC	HL				;NEW
;		LD	(HL),D				;SECTOR
		LD	(HL),DE
		INC	HL
		INC	HL				;FOR
		LD	(HL),B				;DISK ACCESS

		POP	BC				;RECOVER NEW TRACK SECTOR START NUMBER
		LD	A,C				;SUBTRACT
		SUB	E				; TRACK SECTOR START NUMBER
		LD	C,A				;   FROM THE DESIRED NUMBER
		LD	A,B				;     AND LEAVE
		SBC	A,D				;        RESULT
		LD	B,A				;          IN BC
		LD	HL,(Sec_Translate_Address & %FFFF);GET SECTOR XLATE TABLE
		EX	DE,HL				;INTO DE
		CALL.IL	SectorTranslate			;HAVE XIOS TRANSLATE IT

		LD	C,L				;GET IT INTO 
		LD	B,H				;BC

		CALL.IL	SetSector			;HAVE XIOS SET SECTOR
		RET

;	COMPUTE BLOCK TO READ/WRITE

COMBLK:	LD	HL,Block_Shift_Factor & %FFFF
	LD	C,(HL)
	LD	A,(Current_Virtual_Rec & %FFFF)
COMBL1:	OR	A
	RRA
	DEC	C
	JR	NZ,COMBL1

	LD	B,A
	LD	A,8
	SUB	(HL)
	LD	C,A
	LD	A,(Extent_Value & %FFFF)

COMBL2:	DEC	C
	JR	Z,COMBL3

	OR	A
	RLA
	JR	COMBL2

COMBL3:	ADD	A,B
	RET


;	INDEX TO ALLOCATION FIELD OF FCB

INDEX$ON$ALLO$FIELD:
	LD	HL,(FCB_Pointer & %FFFF)
	LD	DE,16
	ADD	HL,DE
	RET


;	GET GROUP POINTER FOR ALLOCATION BLOCK ADDRESSED

GETGRP:	CALL	INDEX$ON$ALLO$FIELD & %FFFF	;POINT TO ALLOCATION FIELD
	ADD	HL,BC	;AIM AT DESIRED BLOCK
	LD	A,(OneByte_Alloc_Blk_Flag & %FFFF)	;GET BLOCK SIZE FLAG
	OR	A,A
	JR	Z,HLPBC	;BRANCH FOR BLOCKS OVER 1K L0552

	LD	L,(HL)	;L GETS BLOCK #
	LD	H,0	;H MUST BE SET 0
	RET	;RETURN WITH BLOCK POINTER


;	MAKE GROUP POINTER FOR DRIVES WITH DSM >255

HLPBC:	ADD	HL,BC	;DOUBLE INDEXED
;	LD	E,(HL)	;GET LOW POINTER
;	INC	HL	;NEXT
;	LD	D,(HL)	;GET HI POINTER
;	EX	DE,HL	;INTO HL

	LD	DE,(HL)
	INC	HL
	EX	DE,HL		;*11
	RET	;RETURN WITH NEXT BLOCK POINTER


;	TAKE SECTOR COUNT FOR DIRECTORY AND GET GROUP POINTER

SECGRP:	CALL	COMBLK & %FFFF	;GET BLOCK NUMBER
	LD	C,A	;INTO C
	LD	B,00	;ZERO B
	CALL	GETGRP	 & %FFFF;GET THE GROUP NUMBER
	LD	(Current_Actual_Rec & %FFFF),HL	;UPDATE RECORD TO ACCESS
	RET


;	TEST CURRENT RECORD LOW & MID FOR RESET

TSTGRP:	LD	HL,(Current_Actual_Rec & %FFFF)	;GET LOW AND MID COUNTER
	LD	A,L	;LO TO ACC
	OR	A,H	;TEST WITH MID
	RET


;	GET ACTUAL SECTOR NUMBER FROM GROUP POINTER

COMSEC:	LD	A,(Block_Shift_Factor & %FFFF)	;GET BLOCK SHIFT
;	LD	C,A
	LD	B,A

	LD	HL,(Current_Actual_Rec & %FFFF)		;GET RECORD LO AND MID
	XOR	A,A

$$:	ADD	HL,HL					;MULTIPLY HL
	ADC	A,A					;CARRY TO ACC
	DJNZ	$B					;CALL	SPINBIT MULTIPLY TO GET NEW RECORD

	LD	(Current_Actual_Rec & %FFFF),HL		;SAVE LO & MID
	LD	(Current_Actual_Rec +2 & %FFFF),A	;THEN HI
	LD	(A_Record_1 & %FFFF),HL			;SAVE LOWER IN DIRECTORY POINTER
	LD	A,(Block_Mask & %FFFF)			;GET BLOCK MASK  was ARECORD: ARECORD OR (VRECORD AND BLKMSK)
	LD	C,A
	LD	A,(Current_Virtual_Rec & %FFFF)		;GET FCB CURRENT RECORD
	AND	A,C					;MASK IT
	LD	HL,Current_Actual_Rec & %FFFF		;POINT TO RECORD
	OR	(HL)					;OR WITH LO RECORD
	LD	(HL),A					;UPDATE IT
	RET


;	MAKE ATTRIBUTE INDEX

Get_FCB_Attributes:
	LD	HL,(FCB_Pointer & %FFFF)
	LD	DE,5	;INDEX TO NAME 4
	ADD	HL,DE	;HL POINTS NAME 4
	LD	E,7Fh	;ASCII MASK IN E
	LD	C,4	;COUNT 4
ATIDX1:	LD	A,(HL)	;GET NAME FIELD TO ACC
	PUSH	AF	;SAVE IT
	RLA	;SHIFT LEFT TO GET ANY ATTRIB
	LD	A,D	;GET D > ACC
	ADC	A,A	;ADD AND CY
	LD	D,A	;SAVE BACK TO D
	POP	AF	;RECOVER NAME BYTE
	AND	E	;DO ASCII MASK
	LD	(HL),A	;UPDATE TO NAME FIELD
	INC	HL	;POINT NEXT
	DEC	C	;COUNT DOWN
	JR	NZ,ATIDX1	;DO NEXT

	LD	A,D	;ELSE GET ACCUMULATED RESULT FROM D > ACC
	ADD	A,A	;*2	MAKE AN INDEX
	ADD	A,A	;*4
	ADD	A,A	;*8
	ADD	A,A	;*16
	RET


;	GET S1 BYTE FROM FCB

PICK$UP$S1$BYTE:
	CALL	GETEX & %FFFF	;GET EX POINTER
	INC	HL	;POINT TO S1
	LD	A,(HL)	;GET S1 VALUE INTO ACC
	RET


;	MAKE ADDRESS OF RANDOM RECORD BASE IN FCB

RANDOM$RECORD$BASE:
	LD	HL,(FCB_Pointer & %FFFF)
	LD	DE,21h
	ADD	HL,DE
	RET


;	MAKE ADDRESS FOR EXTENT FIELD IN FCB

GETEX:	LD	HL,(FCB_Pointer & %FFFF)
	LD	DE,0Ch
	ADD	HL,DE
	RET


;	MAKE ADDRESS FOR LAST RECORD IN LAST EXTENT

Get_Record_Count:
	LD	HL,(FCB_Pointer & %FFFF)	;GET FCB
	LD	DE,0Fh	;INDEX TO EXTENT RECORD COUNT
	ADD	HL,DE	;HL HAS IT
	RET


;	MAKE ADDRESS FOR CURRENT RECORD FIELD IN FCB

SETPT:	CALL	Get_Record_Count & %FFFF
	EX	DE,HL	;DE HAS IT
	LD	HL,17	;INDEX TO CURRENT RECORD
	ADD	HL,DE	;HL HAS IT
	RET


;	ROUTINE TO SET UP EXTENT POINTERS 

FIXEXT:	CALL	SETPT & %FFFF	;POINT TO FCB RECORD
	LD	A,(HL)	;GET INTO ACC
	LD	(Current_Virtual_Rec & %FFFF),A	;AND SAVE IT
	EX	DE,HL	;DE = RECORD,HL = EXT RECORD
	LD	A,(HL)	;GET EXTENT RECORD INTO ACC
	LD	(RecCount_CurrentFCB & %FFFF),A	;SAVE IT
	CALL	GETEX & %FFFF	;GET POINTER TO EXTENT
	LD	A,(Extent_Mask & %FFFF)	;GET EXTENT MASK
	AND	A,(HL)	;MAKE RELATIVE LOCAION
	LD	(Extent_Value & %FFFF),A	;SAVE IT
	RET


;	ROUTINE TO SET UP RECORD COUNTERS 

FIXREC:	CALL	SETPT & %FFFF	;SET RECORD COUNTER
	LD	A,(Sequential_IO_Flag & %FFFF)	;GET DISK CODE
	CP	A,2	;SEE IF 2
	JR	NZ,FIXRC1	;IF NOT BRANCH

	XOR	A	;ELSE CLEAR ACC

FIXRC1:	LD	C,A	;MOVE IT INTO C
	LD	A,(Current_Virtual_Rec & %FFFF)	;GET RECORD
	ADD	A,C	;ADD TO Sequential_IO_Flag
	LD	(HL),A	;UPDATE FCB RECORD
	EX	DE,HL	;DE = FCB REC., HL = EX RECORD
	LD	A,(RecCount_CurrentFCB & %FFFF)	;GET NEW COUNT
	LD	(HL),A	;PUT IN EX RECORD FIELD
	RET


;	MAKE CHECKSUM FOR FCB

DO$FCB$CHECKSUM:
	LD	HL,PD_MultiSector_Count & %FFFF
	LD	A,(HL)				;GET INITIAL BYTE
	INC	HL				;POINT EXTENT FLAG
	ADD	A,(HL)				;ADD IN
	INC	HL				;POINT ATTRIB 7 FLAG
	ADD	A,(HL)				;ADD IN
	INC	HL				;POINT WORKING DRIVE
	ADD	A,(HL)				;ADD IN
	ADD 	A,0BBh				;MAKE CHECK
	LD	HL,(FCB_Pointer & %FFFF)		;GET FCB ADDR.
;	LD	C,0Ch				;DO 12 BYTES
;	CALL	CHEKSUM1 & %FFFF		;MAKE NEW CHECKSUM VALUE

	LD	B,12

$$: 	ADD	A,(HL)				;ADD TO MEMORY LOC.
	INC	HL				;POINT NEXT
	DJNZ	$B				;IF NOT DONE GET NEXT

	INC	HL				;POINT TO S1 FIELD IN FCB
	ADD	A,(HL)				;ADD IN
	INC	HL				;POINT..
	INC	HL				;TO...
	INC	HL				;FCB ALLOCATION FIELD
;	LD	C,16				;16 BYTES TO DO
;	CALL	CHEKSUM1 & %FFFF		;DO NEW CHECKSUM

	LD	B,16

$$: 	ADD	A,(HL)				;ADD TO MEMORY LOC.
	INC	HL				;POINT NEXT
	DJNZ	$B				;IF NOT DONE GET NEXT

	OR	A,A				;FINAL OR
	RET


;	DO CHECKSUM TO S1 FIELD

CHECKSUM$TO$S1$FIELD:
	CALL	DO$FCB$CHECKSUM & %FFFF
	RET	Z

	LD	B,A				;SAVE VALUE IN B
	CALL	PICK$UP$S1$BYTE & %FFFF		;GET S1 BYTE

	CPL					;COMPLIMENT ACC
	ADD	A,B				;ADD TO B
	CPL					;COMPLIMENT AGAIN
	LD	(HL),A				;PUT IT IN S1 BYTE
	RET


;	UPDATE THE S1 FIELD

Reset_ChkSum_FCB:
	XOR	A
	LD	(Compute_FCB_CkSum_Flag & %FFFF),A
	CALL	DO$FCB$CHECKSUM & %FFFF

	RET	NZ

	CALL	PICK$UP$S1$BYTE & %FFFF

	INC	(HL)
	RET


;	FCB CHECKSUM TESTING

FCB$EXT$CHK:
	LD	A,(FCB_High_Extent_Bits & %FFFF)
	CP	A,60h
	JR	NZ,NOT60H

	LD	HL,(FCB_Pointer & %FFFF)
	XOR	A,A
	LD	(HL),A
NOT60H:	JR	DO$FCB$CHECKSUM


;	GENERAL FCB CHECKSUM ROUTINE

FCB$CHECKSUMING:
	XOR	A
	LD	(FCB$CHK$RETURN & %FFFF),A

FCB$CHK$EXIT:
	CALL	FCB$EXT$CHK & %FFFF
	RET	Z

	AND	A,0Fh
	JR	NZ,FCBCHK0

	LD	A,(PD_MultiSector_Count & %FFFF)
	OR	A,A
	JR	Z,FCBCHK0

	CALL	SET$DCNT0$HIGH & %FFFF

	LD	(Do_Not_Close_File & %FFFF),A
	CALL	L0CB3 & %FFFF

	LD	HL,Address_Returned & %FFFF
	INC	(HL)
	JR	Z,FCBCHK0

	LD	(HL),00
	CALL	GET$DIR$RECORD & %FFFF

	LD	B,5
	CALL	Srch_Open_List & %FFFF

	RET	Z

FCBCHK0:POP	HL

FCB$CHK$RETURN:	NOP
	LD	A,0Ah				;FCB CHECKSUM ERROR
	JP	SAVE$STATUS & %FFFF


L069C:	LD	A,0FFh
	LD	(Compute_FCB_CkSum_Flag & %FFFF),A
	RET


SETDBT:	LD	A,(Current_Selected_Disk & %FFFF)

SETVECBIT:PUSH	BC
	LD	B,A
	LD	HL,0001

	OR	A,A
	JR	Z,$F				;don't spin if zero (confirmed it does happen)

SpinHL3:ADD	HL,HL				;SPINBITH
	DJNZ	SpinHL3

$$:	POP	BC
	LD	A,C
	OR	L
	LD	L,A
	LD	A,B
	OR	H
	LD	H,A
	RET


;	GET AND TEST R/O DRIVE VECTOR

ISRO:	LD	HL,(Read_Only_Drv_Vec & %FFFF)


;	DO A TEST OF ANY DRIVE VECTOR AND RETURN RESULT

SET$DRIVE$VECTOR:LD	A,(Current_Selected_Disk & %FFFF)

Test_Vector1:LD	C,A
	OR	A,A
	JR	Z,$F				;skip the spin if count=0

SpinHL4:SRL	H
	RR	L				;SPINHL

	DEC	C
	JR	NZ,SpinHL4

$$:	LD	A,L
	AND	A,01
	RET


;	REST OF MAKE DRIVE RO FUNCTION

SETRO:	LD	HL,Read_Only_Drv_Vec & %FFFF
;	LD	C,(HL)
;	INC	HL
;	LD	B,(HL)
	LD	BC,(HL)

	CALL	SETDBT & %FFFF

	LD	(Read_Only_Drv_Vec & %FFFF),HL

;	LD	HL,(Max_Num_Dir_Entries & %FFFF)
;	INC	HL
;	EX	DE,HL
	LD	DE,(Max_Num_Dir_Entries & %FFFF)
	INC	DE

	LD	HL,(CurDirMaxValue & %FFFF)
;	LD	(HL),E
;	INC	HL
;	LD	(HL),D
	LD	(HL),DE
	RET


;	CHECK FILE FOR RO STATUS

CHKFRO:	CALL	PNTDIR & %FFFF

CHKFRO1:CALL	CHECK$RO$BIT & %FFFF

	RET	NC

	JP	SET$RO$FILE$ERROR & %FFFF


;	CHECK R/O BIT

CHECK$RO$BIT:LD	DE,9
	ADD	HL,DE
	LD	A,(HL)
	RLA
	RET


;	TEST DISK RO VECTOR AND TAKE ACTION

Check_Drv_is_RO:CALL	ISRO & %FFFF			;SEE IF DRIVE SET RO check$write:

	RET	Z				;IF NOT OK

	JP	SET$RO$DISK$ERROR & %FFFF	;ELSE TOO BAD


;	UPDATE DIRECTORY POINTER
;compute the address of a directory element at positon dptr in the buffer

PNTDIR:	LD	HL,(RESBDOS$DMA & %FFFF)	;GET RESBDOS DMA	getdptra:
	LD	A,(Directory_Offset_Ptr & %FFFF)		;GET DIRECTORY OFFSET	dptr:


;	UPDATE ADDRESS POINTER IN HL

UPDATE$ADDRESS:	ADD	A,L			;UPDATE LOWER
	LD	L,A				;INTO L
	RET	NC				;RETURN NO CARRY

	INC	H				;ELSE UPDATE UPPER
	RET


;	GET S2 BYTE

GETS2:	LD	HL,(FCB_Pointer & %FFFF)
	LD	DE,0Eh
	ADD	HL,DE
	LD	A,(HL)
	RET


;	ZERO THE S2 BYTE

ZS2:	CALL	GETS2 & %FFFF

	LD	(HL),00
	RET


;	MAKE EXTENT A VALID NUMBER

MASKEXT: CALL	GETEX & %FFFF			;GET EXTENT
	LD	A,(HL)				;INTO ACC
	AND	A,1Fh				;NO MORE THAN 31
	LD	(HL),A				;RESET IT
	RET


;	SET S2 HIGH BIT TO 1

Set_File_Write_Flag:CALL	GETS2 & %FFFF

	OR	A,80h
	LD	(HL),A
	RET


;	SUBTRACT COUNTER FROM DPH SCRATCH0

SUBSC0:	LD	DE,(Directory_Counter & %FFFF)
	LD	HL,(CurDirMaxValue & %FFFF)

	LD	A,E
	SUB	A,(HL)

	INC	HL
	LD	A,D
	SBC	A,(HL)
	RET


;	CHECK COUNT AGAINST SCRATCH 0 AND DEC IF O.K.

Set_C_Directory:CALL	SUBSC0 & %FFFF

	RET	C

	LD	(HL),DE
	RET


;	DO CHECKSUM OF DIRECTORY AREA & COMPARE WITH CHECK VALUE

CHKSUM:	LD	C,0FFh	;SET DEFAULT RETURN CODE


;	HL CURRENT RECORD - Checksum_Vec_Size

CHKCNG:;	LD	DE,(Current_Actual_Rec & %FFFF)	;DE HAS CURRENT RECORD
	;LD	HL,(Checksum_Vec_Size & %FFFF)		;GET THE CHECK SIZE

	;LD	A,H	;GET HI BYTE TO ACC
	;AND	A,7Fh	;STIP OFF FIXED MEDIA FLAG
	;LD	H,A	;SO H IS VALID
	;CALL	SUBHD & %FFFF	;COMPUTE HL = DE-HL

	LD	HL,(Current_Actual_Rec & %FFFF)	;DE HAS CURRENT RECORD
	LD	DE,(Checksum_Vec_Size & %FFFF)		;GET THE CHECK SIZE

	RES	7,D				;STIP OFF FIXED MEDIA FLA
	CP	A,A
	SBC	HL,DE				;formerly executed by SUBHD subroutine
	EX	DE,HL
	RET	NC				;RETURN IF RECORD NOT IN CHECK AREA

	PUSH	BC				;ELSE SAVE RETURN CODE

;	DO CHECKSUM ACROSS CPM RECORD


	LD	B,128				;BYTE COUNT
	LD	HL,(RESBDOS$DMA & %FFFF)	;FROM DMA AREA
	XOR	A,A				;PRESET ACC

$$: 	ADD	A,(HL)				;ADD TO MEMORY LOC.
	INC	HL				;CALL	SUM128	DO A CHECKSUM ACROSS THIS RECORD
	DJNZ	$B				;IF NOT DONE GET NEXT

	LD	DE,(CurCSVaddress & %FFFF)		;GET ACTIVE VECTOR into DE
	LD	HL,(Current_Actual_Rec & %FFFF)	;HL HAS CURRENT RECORD
	ADD	HL,DE				;ADD IN VECTOR
	POP	BC				;RECOVER RETURN CODE
	INC	C				;SET IT
	JR	Z,MOVE$TO$MEMORY		;BRANCH IF 0
	INC	C				;ELSE UPDATE IT
	JR	Z,TEST$WITH$MEMORY

	CP	A,(HL)
	RET	Z

	CALL	SUBSC0 & %FFFF

	RET	NC
	CALL	ISRO & %FFFF

	CALL	Z,L157B & %FFFF			;DO SOME LOCK BASE AND PD END FLAG STUFF

	JP	SETRO & %FFFF


;	TEST ACC WITH MEMORY LOCATION 

TEST$WITH$MEMORY:
	CP	A,(HL)
	JP	NZ,L1574 & %FFFF		;PRE L157B STUFF IF NZ
	RET


;	MOVE ACC TO MEMORY

MOVE$TO$MEMORY:	LD	(HL),A
	RET


;	WRITE OUT ANY DIRECTORY SECTOR

WRTDS:	CALL	Check_Drv_is_RO & %FFFF
	CALL	CHKSUM & %FFFF
	CALL	SETEMP & %FFFF
	LD	C,1
	CALL	Write_Sector & %FFFF
	JR	SETDMA


;	GET NEXT DIRECTORY SECTOR

GETNXT:	CALL	SETEMP & %FFFF
	CALL	Read_Sector & %FFFF


;	SET UP FOR P.D. DMA ADDRESS

SETDMA:	LD	HL,DMAadrToUse & %FFFF
	JR	SET2


;	SET UP HL FOR RESBDOS DMA

SETEMP:	LD	HL,RESBDOS$DMA & %FFFF


;	GO SET DMA IN XIOS

SET2:	LD		BC,(HL)
	CALL.IL		SetDMAaddress	;*3*
	RET


;	SET FIRST ALLOCATION TO FFFF

Make_FCB_Inv: CALL	Set_File_Write_Flag & %FFFF
	INC	HL
	INC	HL
	LD	A,0FFh
	LD	(HL),A
	INC	HL
	LD	(HL),A
	RET


;	CHECK COUNT FROM ALLOCATION FIELD

CHKCNTALLO: CALL	INDEX$ON$ALLO$FIELD & %FFFF
	JR	CHKCNT0


;	CHECK IF FCB IS VALID

CHECKFCBALLO:	CALL	CHKCNTALLO & %FFFF	;CHECK FOR GOOD ALLOCATION
	RET	NZ	;IF OK
	POP	HL	;ELSE RECOVER HL
	LD	A,9	;SET ERROR TO 9, INVALID FCB
	JP	SAVE$STATUS & %FFFF


;	CHECK 16 BIT COUNT, RETURN 1 IF 0, OR VALUE IF NOT

CHKCNT:	LD	HL,Directory_Counter & %FFFF
CHKCNT0:LD	A,(HL)	;GET LOW BYTE TO ACC
	INC	HL	;POINT NEXT
	CP	(HL)	;TEST WITH NEXT
	RET	NZ	;IF NOT MATCHED RET
	INC	A	;SET ACC TO 1
	RET


;	SHOW THAT WE ARE BEYOND DIRECTORY AREA

SETCNT:	LD	HL,0FFFFh
	LD	(Directory_Counter & %FFFF),HL
	RET


;	MOVE TO NEXT DIRECTORY ENTRY COUNT SET TO LAST ONE LOOKED AT

NXTDIR:	LD	HL,(Max_Num_Dir_Entries & %FFFF)
	LD	DE,(Directory_Counter & %FFFF)	;DIRECTORY Directory_Counter IN PD
	INC	DE
	LD	(Directory_Counter & %FFFF),DE
	CP	A,A
	SBC	HL,DE			;formerly executed by SUBHD subroutine
	EX	DE,HL

	JR	NC,GOTDIR	;WE ARE STILL IN DIRECTORY
	JR	SETCNT


;	GET NEXT DIRECTORY SECTOR OFF DISK

GOTDIR:	LD	A,(Directory_Counter & %FFFF)	;GET DIRECTORY Directory_Counter LOW BYTE
	AND	A,03	;MASK FOR CORRECT ENTRY
	LD	B,5	;SET TO SPIN LOW 3 OVER 5

SPINAB:	ADD	A,A	;MOVE OVER 1 BIT
	DJNZ	SPINAB					;*10


	LD	(Directory_Offset_Ptr & %FFFF),A	;SAVE OFFSET
	OR	A	;SET FLAGS
	RET	NZ	;RETURN NOT 0
	PUSH	BC	;SAVE BC
	CALL	SeekDirEntryRec & %FFFF	;CALCULATE NEXT DIRECTORY SECTOR
	CALL	GETNXT & %FFFF	;GO READ IT
	POP	BC	;GET BC BACK
	JP	CHKCNG & %FFFF


;	ROUTINE GETS AN ALLOCATION BIT INTO POSITION
;	AND SETS POINTER TO ALLOCATION BYTE FOR MARKING BLOCKS

GETBIT:	LD	A,C
	AND	A,07
	INC	A
	LD	E,A
	LD	D,A

	SRL	B
	RR	C

	SRL	B
	RR	C

	SRL	B
	RR	C				;LD	C,3, SPINHL

	LD	HL,(CurALVaddress & %FFFF)
	ADD	HL,BC
	LD	A,(HL)

GETBT0:	RLCA
	DEC	E
	JR	NZ,GETBT0
	RET


;	ROUTINE TO SET ALLOCATION BIT
;	BC HAS GROUP POINTER
;	ENTER WITH E SET WITH CURRENT ALLOCATION BYTE

SETBIT:	PUSH	DE
	CALL	GETBIT & %FFFF

	AND	A,0FEh
	POP	BC
	OR	A,C

L081F:	RRCA
	DEC	D
	JR	NZ,L081F

	LD	(HL),A
	RET


;	UPDATE ALLOCATION MAP

FIXALL:	CALL	PNTDIR & %FFFF
	LD	DE,16
	ADD	HL,DE
	PUSH	BC
	LD	C,17

FIXAL1:	POP	DE
	DEC	C
	RET	Z
	PUSH	DE
	LD	A,(OneByte_Alloc_Blk_Flag & %FFFF)
	OR	A
	JR	Z,$F

	PUSH	BC
	PUSH	HL
	LD	C,(HL)
	LD	B,00
	JR	$F

$$:	DEC	C
	PUSH	BC
	LD	C,(HL)
	INC	HL
	LD	B,(HL)
	PUSH	HL

$$:	LD	A,C
	OR	A,B
	JR	Z,$F

	LD	HL,(Max_Allocation_Number & %FFFF)
	LD	A,L
	SUB	C
	LD	A,H
	SBC	A,B
	CALL	NC,SETBIT & %FFFF

$$:	POP	HL
	INC	HL
	POP	BC
	JR	FIXAL1


;	MAKE ALLOCATION MAP SIZE

GETAL:	LD	HL,(Max_Allocation_Number & %FFFF)	;GET BLOCKS ON DRIVE

	SRL	H			;DIVIDE BY 8
	RR	L

	SRL	H
	RR	L

	SRL	H			;LD	C,3, SPINHL
	RR	L

	INC	HL	;BUMP UP FOR ACTUAL MAP SIZE
	RET


;	HOME DRIVE AFTER LOCK CHECK 1  

HOME$ON$LOCK1:
	CALL	Drv_To_Home & %FFFF	;HOME DISK

	CALL	SETCNT & %FFFF	;SET COUNTER TO 0FFFFH

HOL0:	LD	C,0FEh
	CALL	NXTDIR & %FFFF

	LD	A,(Flush_Drv_Vec_Flag & %FFFF)
	OR	A,A
	RET	NZ

	CALL	CHKCNT & %FFFF	;CHECK FOR DIRECTORY POINTERS

	RET	Z	;RETURN IF NONE
	JR	HOL0


;	GET THE ALLOCATION VECTOR

SETUP$ALLOC:
	LD	HL,(Removable_Test_Vector & %FFFF)
	CALL	SET$DRIVE$VECTOR & %FFFF

	JR	Z,INITIAL$ALLOCATION

	LD	HL,(Removable_Test_Vector & %FFFF)
	CALL	WORK$Removable_Test_Vector & %FFFF

	LD	(Removable_Test_Vector & %FFFF),HL
	XOR	A,A
	LD	(Flush_Drv_Vec_Flag & %FFFF),A
	CALL	LOCKCHK1 & %FFFF

	RET	Z


INITIAL$ALLOCATION:
	CALL	GETAL & %FFFF

	LD	B,H	;SAVE IT IN BC
	LD	C,L
	LD	HL,(CurALVaddress & %FFFF)	;GET VECTOR START POINT

L08A1:	LD	(HL),0	;ZERO IT
	INC	HL	;POINT NEXT
	DEC	BC	;COUNT DOWN
	LD	A,B	;GET HI COUNT TO ACC
	OR	C	;TEST WITH LO COUNT
	JR	NZ,L08A1	;IF NOT DONE FILL NEXT

	LD	HL,(CurDrvLabelByteAdr & %FFFF)	;ELSE GET LABEL FLAG
	LD	(HL),A	;AND SET IT
	LD	HL,(Rsrv_Directory_Blocks & %FFFF)	;GET DIRECTORY ALLOCATION BITS
	EX	DE,HL	;INTO DE
	LD	HL,(CurALVaddress & %FFFF)	;GET START OF ALLOCATION VECTOR
	LD	(HL),E	;WRITE IN DIRECTORY
	INC	HL	;ALLOCATION
	LD	(HL),D	;BITS
	CALL	Drv_To_Home & %FFFF	;HOME THE DRIVE

	LD	HL,(CurDirMaxValue & %FFFF)	;GET SCRATCH 0
	LD	(HL),3	;FILL IN A 03H TO LO
	INC	HL	;NEXT
	LD	(HL),0	;A 00H TO HI
	CALL	SETCNT & %FFFF	;SET COUNTER TO -1

L08C6:	LD	C,0FFh	;SET EXIT CODE AS 0FFH
	CALL	NXTDIR & %FFFF	;SET NEXT DIRECTORY POINTERS

	CALL	CHKCNT & %FFFF	;CHECK THE COUNT
	RET	Z	;RETURN IF NONE
	CALL	PNTDIR & %FFFF	;POINT TO NEXT DIRECTORY ENTRY

	LD	A,DELDAT	;A DELETE BYTE
	CP	(HL)	;TEST WITH DIRECTORY ENTRY
	JR	Z,L08C6	;IF SAME FILE IS ERASED

	LD	A,20h	;20H
	CP	(HL)	;TEST WITH DIR ENTRY
	JR	Z,L08EF	;IF SAME FILE IS LABEL

	LD	A,70h	;MASK FOR OTHER TYPES
	AND	(HL)	;TEST IT
	JR	NZ,L08E9	;DO NOT MARK THIS BLOCK

	LD	C,1	;MARK IN ALLOCATION MAP
	CALL	FIXALL & %FFFF	;DO ALLOCATION MAP UPDATE

L08E9:	CALL	Set_C_Directory & %FFFF	;CHECK IF OVER MAP
	JR	L08C6	;DO NEXT


;	PUT EXTENT INTO ALLOCATION FLAG

L08EF:	LD	DE,0Ch	;INDEX TO EXTENT
	ADD	HL,DE
	LD	A,(HL)	;GET IT INTO ACC
	LD	HL,(CurDrvLabelByteAdr & %FFFF)	;GET LABEL FLAG POINTER
	LD	(HL),A	;UPDATE IT
	JR	L08E9	;FINISH ROUTINE


L08FB:	LD	A,(Directory_Location_Flag & %FFFF)
	JP	SAVE$STATUS & %FFFF


;	ROUTINE TO CHECK EXTENT BYTE

CHKEXT:	PUSH	BC
	PUSH	AF
	LD	A,(Extent_Mask & %FFFF)
	CPL
	LD	B,A
	LD	A,C
	AND	A,B
	LD	C,A
	POP	AF
	AND	A,B
	SUB	A,C
	AND	A,1Fh
	POP	BC
	RET


Get_Directory_Extent:	CALL	SETPT & %FFFF	;POINT TO CR FIELD

	LD	C,16	;16
	LD	B,C	;INTO B
	INC	C	;C = 17
	PUSH	BC	;SAVE BC

L091A:	POP	BC	;RECOVER BC
	DEC	C	;COUNT DOWN FROM 17
	XOR	A	;CLEAR ACC

$$:	DEC	HL	;MOVE BACK ALONG FCB
	DEC	B	;COUNT DOWN FROM 16
	CP	(HL)	;SEE IF ZERO
	JR	NZ,$F	;IF NOT CHECK WHY

	DEC	C	;ELSE MOVE FURTHER DOWN FCB
	JR	NZ,$B

$$:	LD	A,(OneByte_Alloc_Blk_Flag & %FFFF)	;SEE IF BLOCKS ARE <256
	OR	A	;IF ZERO >255
	LD	A,B	;16 COUNTER TO ACC
	JR	NZ,$F	;IF SMALL DRIVE

	RRA	;SHIFT COUNT RT

$$:	PUSH	BC	;SAVE BC
	PUSH	HL	;SAVE FCB
	LD	L,A	;L IS COUNTER
	LD	H,0	;H IS 0
	LD	A,(Block_Shift_Factor & %FFFF)	;GET Block_Shift_Factor INTO ACC
	LD	D,A	;D HAS IT
	LD	A,7	;A HAS 7
	SUB	A,D	;SUB D
	LD	B,A	;GET INTO C, now B
;
$$:	SRL	H
	RR	L
	DJNZ	$B				;SPINHL

	LD	B,L	;B GETS L
	LD	A,(Extent_Mask & %FFFF)	;GET Extent_Mask
	CP	A,B	;TEST WITH B
	POP	HL	;RECOVER HL
	JR	C,L091A	;IF LESS

	CALL	GETEX & %FFFF	;ELSE GET EXTENT

	LD	C,(HL)	;INTO C
	CPL
	AND	A,1Fh
	AND	A,C
	OR	A,B
	POP	BC
	RET


;	PREPARE FOR FILE SEARCH

SEACH$PREP: LD	HL,(FCB_Pointer & %FFFF)	;GET FCB
	LD	(Search_Address & %FFFF),HL	;SHOW IT IS FOR SEARCHA FIELD

SCODE$SET: LD	A,0FFh	;SET RETURN CODE
	LD	(Directory_Location_Flag & %FFFF),A	;SAVE IT
	LD	HL,Search_Length & %FFFF	;POINT SEACRH CODE
	LD	(HL),C	;SET IT UP
	RET


;	SEARCH FOR A SPECIFIED FILE SET FLAGS TO SHOW HOW IT WENT  USED BY ALL FILE ROUTINES

SEARCH:	CALL	SEACH$PREP & %FFFF	;SET UP SEARCH CODE

SEARCH00: CALL	SETCNT & %FFFF	;SET COUNT TO FFFFH
	CALL	Drv_To_Home & %FFFF

SEARCH01: LD	HL,Search_User0_Pass_Flag & %FFFF
	XOR	A,A
	CP	A,(HL)
	LD	(HL),A
	CALL	NZ,L0A67 & %FFFF

	LD	C,00
	CALL	NXTDIR & %FFFF

	CALL	CHKCNT & %FFFF

	JP	Z,NOTFND & %FFFF

;	LD	HL,(Search_Address & %FFFF)	;*
;	EX	DE,HL
	LD	DE,(Search_Address & %FFFF)

	LD	A,(DE)
	CP	A,DELDAT
	JR	Z,SRCH02

	PUSH	DE
	CALL	SUBSC0 & %FFFF

	POP	DE
	JP	NC,NOTFND & %FFFF

SRCH02:	CALL	PNTDIR & %FFFF

	LD	A,(Search_Length & %FFFF)	;L0996 WAS LAB 
	LD	C,A
	LD	B,0
	LD	A,(HL)
	CP	A,DELDAT
	CALL	Z,UPDATE$DIRCNT & %FFFF

	XOR	A,A
	LD	(Search_XFCB_Flag & %FFFF),A
	LD	A,(HL)
	AND	A,0EFh
	CP	A,(HL)
	JR	Z,L09C0

	EX	DE,HL
	CP	A,(HL)
	EX	DE,HL
	JR	NZ,L09C0

	LD	A,(Find_XFCB_Flag & %FFFF)
	OR	A,A
	JR	Z,SEARCH01

	LD	(Search_XFCB_Flag & %FFFF),A
	JR	L0A16


L09C0:	LD	A,C
	OR	A,A
	JR	Z,CHECK$DIR$OVERFLOW

	LD	A,(DE)
	CP	A,'?'
	JR	Z,L0A16

	LD	A,B
	CP	A,0Dh
	JR	Z,L0A16

	CP	A,0Ch
	JR	Z,$F

	CP	A,0Eh
	LD	A,(DE)
	CALL	Z,L0A3D & %FFFF

	SUB	A,(HL)
	AND	A,7Fh
	JR	NZ,L0A4D

	JR	L0A16


$$:	LD	A,(DE)
	PUSH	BC
	PUSH	HL
	LD	HL,(Directory_Count_Save & %FFFF)
	INC	H
	JR	NZ,$F

	LD	HL,(Directory_Counter & %FFFF)
	LD	(Directory_Count_Save & %FFFF),HL
	LD	HL,(Directory_Block_Index & %FFFF)
	LD	(Directory_Block_Save & %FFFF),HL


$$:	POP	HL
	LD	C,(HL)
	CALL	CHKEXT & %FFFF
	LD	B,A
	LD	A,(Search_User0_Pass_Flag & %FFFF)
	INC	A
	JR	Z,L0A81

	XOR	A,A
	LD	(Srch_User_0_File_Open & %FFFF),A
	DEC	A
	LD	(FCB_Exists_Flag & %FFFF),A
	LD	A,B
	POP	BC
	OR	A,A
	JP	NZ,SEARCH01 & %FFFF

L0A16:	INC	DE
	INC	HL
	INC	B
	DEC	C
	JR	L09C0


;	CHECK FOR DIRECTORY BLOCK OVERFLOW

CHECK$DIR$OVERFLOW:
	LD	A,(Search_XFCB_Flag & %FFFF)
	OR	A,A
	JR	Z,SET$DIR$EXITCODE

	LD	A,(Empty_Directory_Count +1 & %FFFF)
	CP	A,0FEh
	CALL	Z,L0A88 & %FFFF

	JP	SEARCH01 & %FFFF



SET$DIR$EXITCODE:
	LD	(Directory_Location_Flag & %FFFF),A
	LD	A,(Directory_Counter & %FFFF)
	AND	A,03
	LD	(Address_Returned & %FFFF),A
	LD	B,A
	INC	B
	RET


L0A3D:	AND	A,'?'
	RET


NOTFND:	CALL	UPDATE$DIRCNT & %FFFF
	CALL	SETCNT & %FFFF


;	PRESET STATUS CODE

PRESET$STATUS$CODE:
	LD	A,0FFh
	LD	B,A
	INC	B
	JP	SAVE$STATUS & %FFFF


L0A4D:	LD	A,B
	OR	A,A
	JP	NZ,SEARCH01 & %FFFF

	LD	A,(HL)
	OR	A,A
	JP	NZ,SEARCH01 & %FFFF

	LD	A,(Srch_User_0_File_Open & %FFFF)
	OR	A,A
	JP	Z,SEARCH01 & %FFFF

	LD	(Search_User0_Pass_Flag & %FFFF),A
	CALL	L0A67 & %FFFF
	JR	L0A16


L0A67:	PUSH	HL
	PUSH	DE
	PUSH	BC
	LD	DE,Directory_Count_Save & %FFFF
	LD	HL,Count_0_Save & %FFFF
	LD	B,4

$$:	LD	A,(DE)
	LD	C,A
	LD	A,(HL)
	LD	(DE),A
	LD	(HL),C
	INC	HL
	INC	DE
;	DEC	B
;	JR	NZ,L0A72
	DJNZ	$B

	
	POP	BC
	POP	DE
	POP	HL
	RET



L0A81:	OR	A,B
	POP	BC
	LD	BC,SEARCH01 & %FFFF
	PUSH	BC
	RET	NZ

L0A88:	CALL	L0A93 & %FFFF


UPDATE$DIRCNT:	PUSH	HL
	LD	HL,(Empty_Directory_Count & %FFFF)
	INC	H
	JR	NZ,$F

L0A93:	LD	HL,(Directory_Counter & %FFFF)
	LD	(Empty_Directory_Count & %FFFF),HL
	LD	HL,(Directory_Block_Index & %FFFF)
	LD	(Empty_Directory_Block & %FFFF),HL
$$:	POP	HL
	RET


;	SET DIRCOUNT HI AS FE

JAM$DIRCOUNTHI:	LD	A,0FFh

L0AA3:	LD	(Find_XFCB_Flag & %FFFF),A
	LD	A,0FEh
	LD	(Empty_Directory_Count +1 & %FFFF),A
	RET


L0AAC:	LD	A,(Empty_Directory_Count +1 & %FFFF)
	CP	A,0FEh
	RET	Z

	CALL	Set_Dir_Cnt_Dir_Blk & %FFFF

	XOR	A,A
	CALL	L0AA3 & %FFFF

	LD	HL,(Search_Address & %FFFF)
	LD	A,(HL)
	OR	A,10h
	LD	(HL),A
	LD	C,0Ch
	CALL	SCODE$SET & %FFFF

	JP	SEARCH01 & %FFFF


L0AC8:	CALL	Check_Drv_is_RO & %FFFF

	CALL	Get_FCB_Attributes & %FFFF

	LD	(Attributes & %FFFF),A
	CALL	L13B2 & %FFFF

	PUSH	AF
	CALL	JAM$DIRCOUNTHI & %FFFF

	LD	C,0Ch
	CALL	SEARCH & %FFFF

	POP	BC
	JR	Z,L0B36

	LD	A,B
	OR	A,A
	JP	NZ,L12A8 & %FFFF

	LD	A,(Attributes & %FFFF)
	RLA
	JR	C,L0B02

	LD	HL,(FCB_Pointer & %FFFF)
	CALL	LOOK$FOR$QMARK & %FFFF

	JR	Z,L0B02

	CALL	L14CD & %FFFF
	CALL	CHKFRO & %FFFF
	JR	L0B1A


L0AFF:	JR	Z,L0B0E
L0B02:	CALL	L14CD & %FFFF
	CALL	CHKFRO & %FFFF
	CALL	SEARCH01 & %FFFF
	JR	L0AFF


L0B0E:	LD	A,(Attributes & %FFFF)
	RLA
	JR	C,L0B36

	LD	C,0Ch
	CALL	SEARCH & %FFFF

L0B1A:	JR	Z,L0B36

L0B1D:	CALL	L14D5 & %FFFF
	CALL	PNTDIR & %FFFF
	LD	A,(HL)
	AND	A,10h
	LD	(HL),DELDAT & %FFFF
	LD	C,00
	CALL	Z,FIXALL & %FFFF
	CALL	WRTDS & %FFFF
	CALL	SEARCH01 & %FFFF
	JR	L0B1A


L0B36:	CALL	L0AAC & %FFFF

	JR	NZ,L0B1D
	JP	L08FB & %FFFF


L0B3F:	LD	D,B
	LD	E,C

L0B41:	LD	A,C
	OR	A,B
	JR	Z,L0B52

	DEC	BC
	PUSH	DE
	PUSH	BC
	CALL	GETBIT & %FFFF
	RRA
	JR	NC,L0B6D

	POP	BC
	POP	DE

L0B52:	LD	HL,(Max_Allocation_Number & %FFFF)
	LD	A,E
	SUB	A,L
	LD	A,D
	SBC	A,H
	JR	NC,L0B75

	INC	DE
	PUSH	BC
	PUSH	DE
	LD	B,D
	LD	C,E
	CALL	GETBIT & %FFFF
	RRA
	JR	NC,L0B6D

	POP	DE
	POP	BC
	JR	L0B41



L0B6D:	RLA
	INC	A
	CALL	L081F & %FFFF

	POP	HL
	POP	DE
	RET


L0B75:	LD	A,C
	OR	A,B
	JR	NZ,L0B41

	LD	HL,00
	RET


;	DO ASCII MASK ON STRING IN FCB

SET$ANY$BIT7:	LD	D,80h

FCB$ACSI$MASK:	CALL	DIR$INDEX & %FFFF
	INC	C

MSKFCB0:DEC	C
	JR	Z,GET$AND$WRT$DIRSEC
	LD	A,(HL)	;GET BYTE
	AND	A,B	;AND WITH WHAT WAS IN D
	PUSH	BC	;SAVE BC
	LD	B,A	;B HAS MASKED BYTE
	LD	A,(DE)	;ACC HAS BYTE FROM (DE)
	AND	A,7Fh	;ASCII MASK IT
	OR	A,B	;TEST WITH B MASKED BYTE
	LD	(HL),A	;SET BACK IN (HL)
	POP	BC	;RECOVER BC
	INC	HL	;POINT NEXT
	INC	DE	;AND HERE
	JR	MSKFCB0	;DO NEXT


;	INDEX INTO ANY DIRECTORY ENTRY

DIR$INDEX: PUSH	DE
	LD	B,00
	LD	HL,(FCB_Pointer & %FFFF)
	ADD	HL,BC
	EX	DE,HL
	CALL	PNTDIR & %FFFF

	POP	BC
	RET


;	GET AND WRITE DIRECTORY SECTOR

GET$AND$WRT$DIRSEC:
	CALL	SeekDirEntryRec & %FFFF
	JP	WRTDS & %FFFF


;	LOOK FOR ILLEGAL ? IN FCB'S

CHECK$QMARK$INFCB:
	LD	HL,(FCB_Pointer & %FFFF)

SEARCHA$QMARKS:
	CALL	LOOK$FOR$QMARK & %FFFF	;TEST FOR ANY ?
	RET	NZ	;SHOW NONE
	LD	A,9	;ELSE SET ERROR AS ILLEGAL ?
	POP	HL	;GET BACK HL
	JP	ERROR$CODE$TOC & %FFFF


;	TEST FOR ANY ? IN FCB

LOOK$FOR$QMARK:
	LD	B,'?'	;3FH
	LD	C,0BH	;TEST ALL 11 NAME BYTES

QLOOP:	INC	HL	;FIRST ENTRY
	LD	A,B	;PUT TEST BYTE IN ACC
	SUB	(HL)	;SUBTRACT RAM
	AND	A,B	;AND WITH TEST BYTE
	RET	Z	;IF SAME ITS A 0
	DEC	C	;ELSE TRY NEXT
	JR	NZ,QLOOP	;GO DO IT

	OR	A,A	;SET FLAG TO SHOW NO MATCH
	RET


;	LOOK LIKE XFCB RC FIELD IS SET TO DRIVE

SET$XFCB$RC:
	LD	HL,(FCB_Pointer & %FFFF)	;FCB START
	LD	A,(HL)	;INTO ACC
	LD	BC,10h	;INDEX TO RC
	ADD	HL,BC	;MAKE IT
	LD	(HL),A	;SET IT FROM ACC
	RET


L0BD0:	CALL	Patch15 & %FFFF
	CALL	CHECK$QMARK$INFCB & %FFFF
	CALL	L1291 & %FFFF
	CALL	JAM$DIRCOUNTHI & %FFFF
	CALL	SET$XFCB$RC & %FFFF
	LD	(Search_Address & %FFFF),HL
	CALL	SEARCHA$QMARKS & %FFFF
	LD	C,0CH
	CALL	SCODE$SET & %FFFF
	CALL	SEARCH00 & %FFFF
	JP	NZ,L1D83 & %FFFF

	CALL	L0AAC & %FFFF
	CALL	NZ,L0B1D & %FFFF

	CALL	SET$XFCB$RC & %FFFF
	CALL	JAM$DIRCOUNTHI & %FFFF
	LD	C,0Ch
	CALL	SEARCH & %FFFF
	RET	Z

	CALL	CHKFRO & %FFFF
	CALL	L14D5 & %FFFF

$$:	LD	C,10h
	LD	E,0Ch
	CALL	SET$ANY$BIT7 & %FFFF
	CALL	SEARCH01 & %FFFF
	JR	NZ,$B

	CALL	L0AAC & %FFFF
	JP	Z,L08FB & %FFFF

	CALL	SET$XFCB$RC & %FFFF
	JR	$B



L0C21:	CALL	Patch16 & %FFFF
	LD	C,0Ch
	CALL	SEARCH & %FFFF
	RET	Z

	CALL	L14D5 & %FFFF

L0C2D:	LD	C,00
	LD	E,0Ch
	CALL	DIR$INDEX & %FFFF


;		SUB	A,A
;		CP	A,C

;	CALL	NZ,MOVE & %FFFF

		SUB	A,A
		CP	A,C			;added this test in case C=0 bytes to move
		JR	Z,$F

		LD		A,B
		LD		B,00
		EX		DE,HL
		LDIR
		EX		DE,HL
		LD		B,A

$$:	CALL	GET$AND$WRT$DIRSEC & %FFFF
	CALL	SEARCH01 & %FFFF
	JP	Z,L08FB & %FFFF

	JR	L0C2D



L0C43:	LD	C,0Fh
	CALL	SEARCH & %FFFF
L0C48:	RET	Z

L0C49:	CALL	Set_File_Write_Flag & %FFFF
	LD	E,A
	PUSH	HL
	DEC	HL
	DEC	HL
	LD	D,(HL)
	PUSH	DE
	CALL	PNTDIR & %FFFF
;	EX	DE,HL
;	LD	HL,(FCB_Pointer & %FFFF)
;	LD	C,32
;	PUSH	DE
;	CALL	MOVE & %FFFF
;	POP	DE

		PUSH		HL			;save what PNTDIR provides in HL
		LD		BC,32
		LD		DE,(FCB_Pointer & %FFFF)
		LDIR
		POP		DE			;set DE = PNTDIR returned value

	LD	HL,0Ch
	ADD	HL,DE
	LD	C,(HL)

	POP	DE
	POP	HL
	LD	(HL),E
	DEC	HL
	DEC	HL
	LD	(HL),D

L0C6B:	LD	B,00
	EX	DE,HL
	LD	HL,3
	ADD	HL,DE
	LD	A,(DE)
	CP	A,C
	JR	Z,L0CCE

	LD	A,00
	JR	NC,$F

	LD	A,128
	LD	B,(HL)
$$:	LD	(HL),A

L0C80:	LD	A,B
	LD	(Dir_Extent_Rec_Count & %FFFF),A
	RET


L0C85:	LD	A,(HL)
	INC	HL
	OR	A,(HL)
	DEC	HL
	RET	NZ
	LD	A,(DE)
	LD	(HL),A
	INC	DE
	INC	HL
	LD	A,(DE)
	LD	(HL),A
	DEC	DE
	DEC	HL
	RET

;RESTORE$RC:
;	HL = .FCB(EXTNUM)
;	IF ACTUAL$RC ~= 0 THEN RCOUNT = ACTUAL$RC

L0C93:	PUSH	HL
	LD	A,(Dir_Extent_Rec_Count & %FFFF)
	OR	A,A
	JR	Z,$F

	LD	DE,3
	ADD	HL,DE
	LD	(HL),A

$$:	POP	HL
	RET


L0CA2:	XOR	A,A
	LD	(Address_Returned & %FFFF),A
	LD	(Do_Not_Close_File & %FFFF),A
	CALL	ISRO & %FFFF
	RET	NZ

	CALL	GETS2 & %FFFF
	AND	A,80h
	RET	NZ

L0CB3:	CALL	L069C & %FFFF

	CALL	Get_Directory_Extent & %FFFF
	LD	C,A
	LD	B,(HL)
	PUSH	BC
	CALL	L0CE2 & %FFFF
	CALL	Get_Directory_Extent & %FFFF
	POP	BC
	CP	A,B
	JR	NZ,$F

	CP	A,C
	RET	Z

$$:	LD	(HL),B
	LD	C,A
	JR	L0C6B



L0CCE:	CALL	L0C80 & %FFFF
	LD	A,(HL)
	OR	A,A
	RET	NZ

	CALL	Get_Directory_Extent & %FFFF
	CP	A,(HL)
	RET	C

	LD	A,C
	OR	A,A
	RET	Z

	LD	A,(FCN$SAVE & %FFFF)
	JP	Patch000 & %FFFF



L0CE2:	CALL	L0C93 & %FFFF
	LD	A,B
	CP	A,C
	LD	(HL),C
	CALL	NZ,L0C6B & %FFFF

	XOR	A,A
	LD	(Dir_Extent_Rec_Count & %FFFF),A
	NOP
	LD	C,0Fh
	CALL	SEARCH & %FFFF

	RET	Z
	LD	BC,10h
	CALL	PNTDIR & %FFFF

	ADD	HL,BC
	EX	DE,HL
	LD	HL,(FCB_Pointer & %FFFF)
	ADD	HL,BC
	LD	C,10h

L0D04:	LD	A,(OneByte_Alloc_Blk_Flag & %FFFF)
	OR	A,A
	JR	Z,L0D1F

	LD	A,(HL)
	OR	A,A
	LD	A,(DE)
	JR	NZ,$F

	LD	(HL),A

$$:	OR	A,A
	JR	NZ,$F

	LD	A,(HL)
	LD	(DE),A

$$:	CP	A,(HL)
	JR	NZ,Merge_Error

	JR	L0D34


L0D1F:	CALL	L0C85 & %FFFF

	EX	DE,HL
	CALL	L0C85 & %FFFF

	EX	DE,HL
	LD	A,(DE)
	CP	A,(HL)
	JR	NZ,Merge_Error

	INC	DE
	INC	HL
	LD	A,(DE)
	CP	A,(HL)
	JR	NZ,Merge_Error

	DEC	C

L0D34:	INC	DE
	INC	HL
	DEC	C
	JR	NZ,L0D04

	LD	BC,0FFECh
	ADD	HL,BC
	EX	DE,HL
	ADD	HL,BC
	LD	A,(DE)
	CP	(HL)
	JR	NC,$F

	EX	DE,HL

$$:	PUSH	AF


;	fcb extent number >= dir extent number

		LD	(HL),A			 ;buff(ext) = fcb(ext)

;	update directory record count field

		LD	BC,3			;LD BC,(reccnt-extnum)
		ADD	HL,BC
		EX	DE,HL
		ADD	HL,BC			;DE=.buff(reccnt), HL=.fcb(reccnt)


;	under mp/m reccnt may have been extended by another process - if extents match, set
;	both reccnt fields to the higher value

		POP	AF

; **** PATCH 2.1
; This patch only updates fcb(rc) if in unlocked mode.

		JP	Patch0000 & %FFFF

;	Replaced Code:  (by DRI)

DM_Set_05:	LD	A,(DE)
		CP	A,(HL)
		JR	C,DM_Set_1

		LD	(HL),A 			;fcb(reccnt)=buff(reccnt)

DM_Set_1:	LD	A,(HL)
		LD	(DE),A 			;buff(reccnt)=fcb(reccnt)

		LD	A,(Do_Not_Close_File & %FFFF)
		OR	A,A
		RET	NZ


;	SET T3' to OFF INDICATING FILE UPDATE

		CALL	PNTDIR & %FFFF
		LD	DE,11
		ADD	HL,DE
		LD	A,(HL)
		AND	A,7Fh
		LD	(HL),A
		CALL	Set_File_Write_Flag & %FFFF

		JP	GET$AND$WRT$DIRSEC & %FFFF ;ok to "wrdir" here - 1.4 compatible


Merge_Error:	CALL	Make_FCB_Inv & %FFFF
		LD	HL,Address_Returned & %FFFF
		DEC	(HL)
		RET


Set_Empty_Dir_Cnt:	LD	HL,0FFFFh
		LD	(Empty_Directory_Count & %FFFF),HL
		RET


;	COUNT DOWN 4 DIRECTORY ENTRIES

Set_Dir_Cnt_Dir_Blk:
		LD	HL,(Empty_Directory_Count & %FFFF)	;GET COUNT
		LD	A,0FCh					;MASK FOR LOW
		AND	A,L					;MASK THEM OFF
		LD	L,A					;UPDATE LOW
		DEC	HL					;UPDATE COUNTER
		LD	(Directory_Counter & %FFFF),HL		;NEW Directory_Counter
		LD	HL,(Empty_Directory_Block & %FFFF)
		LD	(Directory_Block_Index & %FFFF),HL
		RET


Set_DirCnt_Eq_Emty_DirCnt:;	LD	HL,Directory_Count_Save & %FFFF
;	LD	DE,Empty_Directory_Count & %FFFF
;	LD	C,4
;	JP	MOVE & %FFFF		;suspect, possible supposed to MOVE & %FFFF

		LD	HL,Empty_Directory_Count & %FFFF
		LD	DE,Directory_Count_Save & %FFFF

		LD		A,B
		LD		BC,4
		LDIR
		EX		DE,HL
		LD		B,A			;in case B was of values
		RET


;	create a new file by creating a directory entry then opening the file


MakeandOpenNewFile:LD	HL,Empty_Directory_Count & %FFFF
		CALL	CHKCNT0 & %FFFF
		JP	Z,PRESET$STATUS$CODE & %FFFF

		CALL	Set_Dir_Cnt_Dir_Blk & %FFFF
		CALL	Check_Drv_is_RO & %FFFF 	;may be write protected
		LD	HL,(FCB_Pointer & %FFFF)
		PUSH	HL				;save fcb address, look for e5
		LD	HL,EmptyFCB_E5h & %FFFF
		LD	(FCB_Pointer & %FFFF),HL	;FCB_Pointer = .empty
		LD	C,1
		CALL	SEACH$PREP & %FFFF

		CALL	SEARCH01 & %FFFF		;zero flag set if no space

		POP	HL 				;recall info address
		LD	(FCB_Pointer & %FFFF),HL 	;in case we return here
		RET	Z 				;return with error condition 255 if not found


;	RETURN EARLY IF MAKING AN XFCB

		LD	A,(Make_And_Srch_XFCB_Flg & %FFFF)
		OR	A,A
		RET	NZ

;	clear the remainder of the fcb	CLEAR S1 BYTE

		LD	DE,13
		ADD	HL,DE
		LD	(HL),D
		INC	HL

;	CLEAR AND SAVE FILE WRITE FLAG OF MODNUM

		LD	A,(HL)
		PUSH	AF
		PUSH	HL
		AND	A,'?'
		LD	(HL),A
		INC	HL
		LD	C,17				;fcblen-namlen number of bytes to fill

$$:		LD	(HL),D
		INC	HL
		DEC	C
		JR	NZ,$B

		CALL	Set_C_Directory & %FFFF 	;may have extended the directory

;	now copy entry to the directory

		LD	C,00
		LD	DE,32				;FCB length
		CALL	FCB$ACSI$MASK & %FFFF


;	AND RESTORE THE FILE WRITE FLAG

		POP	HL
		POP	AF
		LD	(HL),A


;	and set the FCB write flag to "1"

		XOR	A,A
		LD	(Dir_Extent_Rec_Count & %FFFF),A
		JP	Set_File_Write_Flag & %FFFF


;close the current extent, and open the next one if possible.  RMF is true if in read mode

L0DF1:	CALL	GETS2 & %FFFF
	LD	(Open_Reel_Module & %FFFF),A
	CALL	GETEX & %FFFF
	LD	A,(HL)
	LD	C,A
	INC	C
	CALL	CHKEXT & %FFFF
	JR	Z,L0E6A

	PUSH	HL
	PUSH	BC
	CALL	L0CA2 & %FFFF
	POP	BC
	POP	HL
	LD	A,(Address_Returned & %FFFF)
	INC	A
	RET	Z

	LD	A,1Fh
	AND	A,C
	LD	(HL),A
	JR	NZ,$F

	INC	HL
	INC	HL
	INC	(HL)
	LD	A,(HL)
	AND	A,'?'
	JR	Z,L0E53

$$:	CALL	Set_Empty_Dir_Cnt & %FFFF
	CALL	SET$DCNT0$HIGH & %FFFF
	LD	C,0Fh
	CALL	SEARCH & %FFFF
	JR	NZ,L0E43

	LD	A,(Lock_Unlock_F42_F43 & %FFFF)
	INC	A
	JR	Z,L0E53

	CALL	MakeandOpenNewFile & %FFFF
	JR	Z,L0E53

	CALL	L1805 & %FFFF
	CALL	L069C & %FFFF
	JR	L0E49


L0E43:	CALL	L069C & %FFFF

	CALL	L0C49 & %FFFF

L0E49:	CALL	FIXEXT & %FFFF
	XOR	A,A
	LD	(Current_Virtual_Rec & %FFFF),A
	JP	SAVE$STATUS & %FFFF


L0E53:	CALL	GETS2 & %FFFF

	LD	A,(Open_Reel_Module & %FFFF)
	LD	(HL),A
	DEC	HL
	DEC	HL
	LD	A,(HL)
	DEC	A
	AND	A,1Fh
	LD	(HL),A
	CALL	L069C & %FFFF
	CALL	Set_Lock_Return_to_1 & %FFFF
	JP	Set_File_Write_Flag & %FFFF


L0E6A:	LD	(HL),C

	CALL	Get_Directory_Extent & %FFFF

	LD	C,A
	CALL	L0C93 & %FFFF
	CALL	L0C6B & %FFFF
	JR	L0E49



L0E78:	LD	A,1
	LD	(Sequential_IO_Flag & %FFFF),A

L0E7D:	CALL	CHECKFCBALLO & %FFFF
	LD	A,0FFh
	LD	(Lock_Unlock_F42_F43 & %FFFF),A
	LD	(Do_Not_Close_File & %FFFF),A
	CALL	FIXEXT & %FFFF

$$:	LD	A,(Current_Virtual_Rec & %FFFF)
	LD	HL,RecCount_CurrentFCB & %FFFF
	CP	A,(HL)
	JR	C,L0EAD

	CALL	Test_Disk_FCB & %FFFF
	JR	NZ,$B

	LD	A,(Current_Virtual_Rec & %FFFF)
	CP	A,80h
	JP	NZ,Set_Lock_Return_to_1 & %FFFF

	CALL	L0DF1 & %FFFF
	LD	A,(Address_Returned & %FFFF)
	OR	A,A
	JP	NZ,Set_Lock_Return_to_1 & %FFFF

L0EAD:	CALL	SECGRP & %FFFF
	CALL	TSTGRP & %FFFF
	JR	NZ,$F

	CALL	Test_Disk_FCB & %FFFF
	JR	NZ,$B
	JP	Z,Set_Lock_Return_to_1 & %FFFF

$$:	CALL	COMSEC & %FFFF
	CALL	SeekTrack & %FFFF
	CALL	Read_Sector & %FFFF
	JP	FIXREC & %FFFF



Test_Unlocked:	LD	A,(FCB_High_Extent_Bits & %FFFF)
	AND	A,80h
	RET



Test_Disk_FCB:	CALL	Test_Unlocked & %FFFF
	RET	Z

	LD	A,(Do_Not_Close_File & %FFFF)
	OR	A,A
	RET	Z

	CALL	L0CB3 & %FFFF

L0EDD:	POP	DE
	LD	HL,Address_Returned & %FFFF
	INC	(HL)
	LD	A,0Bh
	JP	Z,SAVE$STATUS & %FFFF

	LD	(HL),00
	PUSH	DE
	CALL	Get_Record_Count & %FFFF

	LD	A,(HL)
	LD	(RecCount_CurrentFCB & %FFFF),A
	XOR	A,A
	LD	(Do_Not_Close_File & %FFFF),A
	INC	A
	RET



L0EF7:	CALL	GETS2 & %FFFF
	AND	A,7Fh
	LD	(HL),A
	RET



L0EFE:	LD	A,1
	LD	(Sequential_IO_Flag & %FFFF),A

L0F03:	LD	A,00
	LD	(Lock_Unlock_F42_F43 & %FFFF),A
	CALL	Check_Drv_is_RO & %FFFF
	LD	A,(XFCB_ReadOnly_Flag & %FFFF)
	OR	A,A
	LD	A,3
	JP	NZ,ERROR$CODE$TOC & %FFFF

	LD	A,(FCB_High_Extent_Bits & %FFFF)
	AND	A,40h
	LD	A,3
	JP	NZ,ERROR$CODE$TOC & %FFFF

	LD	HL,(FCB_Pointer & %FFFF)
	CALL	CHKFRO1 & %FFFF

	CALL	CHECKFCBALLO & %FFFF

	CALL	FIXEXT & %FFFF

	LD	A,(Current_Virtual_Rec & %FFFF)
	CP	A,80h
	JR	C,$F

	CALL	L0DF1 & %FFFF

	LD	A,(Address_Returned & %FFFF)
	OR	A,A
	RET	NZ

$$:	LD	A,0FFh

	LD	(Do_Not_Close_File & %FFFF),A

L0F3F:	CALL	SECGRP & %FFFF

	CALL	TSTGRP & %FFFF
	JR	Z,L0F68

	CALL	Test_Unlocked & %FFFF
	JR	Z,$F

	CALL	COMSEC & %FFFF
	LD	C,A
	LD	A,(MultiSector_Count & %FFFF)
	LD	B,A
	PUSH	BC
	CALL	L17AB & %FFFF
	POP	BC
	LD	A,C
	LD	C,00
	PUSH	BC
	JR	L0FBC


$$:	INC	A
	LD	C,00
	JR	NZ,L0FB8

L0F68:	CALL	Test_Disk_FCB & %FFFF

	JR	NZ,L0F3F

	CALL	COMBLK & %FFFF
	LD	(DMindex_For_Disk_Write & %FFFF),A
	LD	BC,00
	OR	A,A
	JR	Z,$F

	LD	C,A
	DEC	BC
	CALL	GETGRP & %FFFF
	LD	B,H
	LD	C,L

$$:	CALL	L0B3F & %FFFF
	LD	A,L
	OR	A,H
	JR	NZ,$F

	LD	A,2
	JP	SAVE$STATUS & %FFFF


$$:	CALL	L069C & %FFFF

	LD	(Current_Actual_Rec & %FFFF),HL

	EX	DE,HL
	LD	HL,(FCB_Pointer & %FFFF)
	LD	BC,16
	ADD	HL,BC
	LD	A,(OneByte_Alloc_Blk_Flag & %FFFF)
	OR	A,A
	LD	A,(DMindex_For_Disk_Write & %FFFF)
	JR	Z,$F

	CALL	UPDATE$ADDRESS & %FFFF

	LD	(HL),E
	JR	L0FB6

$$:	LD	C,A
	LD	B,00
	ADD	HL,BC
	ADD	HL,BC
	LD	(HL),E
	INC	HL
	LD	(HL),D

L0FB6:	LD	C,2

L0FB8:	PUSH	BC
	CALL	COMSEC & %FFFF	;056BH

L0FBC:	LD	D,A
	LD	A,(Sequential_IO_Flag & %FFFF)
	DEC	A
	DEC	A
	JR	NZ,L1001

	POP	BC
	PUSH	BC
	LD	A,C
	DEC	A
	DEC	A
	JR	NZ,L1001

	PUSH	DE
	LD	HL,(RESBDOS$DMA & %FFFF)
	LD	D,A

$$:	LD	(HL),A
	INC	HL
	INC	D
	JP	P,$B & %FFFF

	CALL	SETEMP & %FFFF
	LD	HL,(A_Record_1 & %FFFF)
	LD	C,2

$$:	LD	(Current_Actual_Rec & %FFFF),HL
	PUSH	BC
	CALL	SeekTrack & %FFFF
	POP	BC
	CALL	Write_Sector & %FFFF
	LD	HL,(Current_Actual_Rec & %FFFF)
	LD	C,00
	LD	A,(Block_Mask & %FFFF)
	LD	B,A
	AND	A,L
	CP	B
	INC	HL
	JR	NZ,$B

	POP	AF
	LD	(Current_Actual_Rec & %FFFF),A
	CALL	SETDMA & %FFFF

L1001:	CALL	SeekTrack & %FFFF
	POP	BC
	LD	A,(Current_Virtual_Rec & %FFFF)
	LD	B,A
	PUSH	BC
	LD	HL,Block_Mask & %FFFF
	AND	A,(HL)
	JR	Z,$F

	LD	C,00

$$:	CALL	Write_Sector & %FFFF
	POP	BC
	LD	A,B
	LD	HL,RecCount_CurrentFCB & %FFFF
	CP	A,(HL)
	JR	C,L1035

	LD	(HL),A
	INC	(HL)
	CALL	Test_Unlocked & %FFFF
	JR	Z,$F

	LD	A,(Block_Mask & %FFFF)
	LD	B,A
	INC	B
	CPL
	LD	C,A
	LD	A,(HL)
	DEC	A
	AND	C
	ADD	A,B
	LD	(HL),A

$$:	LD	C,2

L1035:	DEC	C
	DEC	C
	JR	NZ,$F

	CALL	L0EF7 & %FFFF
	CALL	Test_Unlocked & %FFFF
	JR	Z,$F

	LD	A,(RecCount_CurrentFCB & %FFFF)
	CALL	Get_Record_Count & %FFFF
	LD	(HL),A
	CALL	L0CA2 & %FFFF
	CALL	L0EDD & %FFFF

$$:	CALL	GETS2 & %FFFF
	AND	A,40h
	JR	NZ,$F

	LD	A,(HL)
	OR	A,40h
	LD	(HL),A
	CALL	L0EF7 & %FFFF

$$:	JP	FIXREC & %FFFF

L1062:	XOR	A
	LD	(Sequential_IO_Flag & %FFFF),A

L1066:	PUSH	BC
	LD	HL,(FCB_Pointer & %FFFF)
	EX	DE,HL
	LD	HL,33
	ADD	HL,DE
	LD	A,(HL)
	AND	A,7Fh
	PUSH	AF
	LD	A,(HL)
	RLA
	INC	HL
	LD	A,(HL)
	RLA
	AND	A,1Fh
	LD	C,A
	LD	A,(HL)
	AND	A,0F0h
	INC	HL
	OR	(HL)
	RRCA
	RRCA
	RRCA
	RRCA
	LD	B,A
	LD	A,(HL)
	AND	A,0FCh
	POP	HL
	LD	L,6
	LD	A,H
	JR	NZ,L1113

	LD	HL,20h
	ADD	HL,DE
	LD	(HL),A
	PUSH	DE
	CALL	CHKCNTALLO & %FFFF
	POP	DE
	JR	Z,$F

	LD	HL,0Eh
	ADD	HL,DE
	LD	A,B
	SUB	A,(HL)
	AND	A,'?'
	JR	NZ,$F

	LD	HL,0Ch
	ADD	HL,DE
	LD	A,(HL)
	CP	A,C
	JR	Z,L1106

	CALL	CHKEXT & %FFFF
	JR	NZ,$F

	CALL	Patch0 & %FFFF
	LD	(HL),C
	LD	C,A
	CALL	L0C93 & %FFFF
	CALL	L0C6B & %FFFF
	JR	L1106



$$:	PUSH	BC
	PUSH	DE
	CALL	L0CA2 & %FFFF
	POP	DE
	POP	BC
	LD	L,3
	LD	A,(Address_Returned & %FFFF)
	INC	A
	JR	Z,L1113

	CALL	Set_Empty_Dir_Cnt & %FFFF
	CALL	SET$DCNT0$HIGH & %FFFF

	LD	HL,0Ch
	ADD	HL,DE
	PUSH	HL
	LD	D,(HL)
	LD	(HL),C
	INC	HL
	INC	HL
	LD	A,(HL)
	LD	E,A
	PUSH	DE
	AND	A,40h
	OR	A,B
	LD	(HL),A
	CALL	L0C43 & %FFFF
	LD	A,(Address_Returned & %FFFF)
	INC	A
	JP	NZ,L1305 & %FFFF

	POP	DE
	POP	HL
	POP	BC
	PUSH	BC
	PUSH	HL
	PUSH	DE
	LD	L,4
	INC	C
	JR	Z,L110B

	CALL	MakeandOpenNewFile & %FFFF
	JP	L12FD & %FFFF


L1106:	POP	BC
	XOR	A,A
	JP	SAVE$STATUS & %FFFF


L110B:	POP	DE
	EX	(SP),HL
	LD	(HL),D
	INC	HL
	INC	HL
	LD	(HL),E
	POP	HL
	NOP

L1113:	POP	BC
	LD	A,L
	LD	(Address_Returned & %FFFF),A
	RET


L1119:	LD	C,0FFh
	CALL	L1062 & %FFFF
;	CALL	Z,L0E7D
;	RET

	JP	Z,L0E7D & %FFFF
	RET


L1122:	LD	C,00
	CALL	L1062 & %FFFF
;	CALL	Z,L0F03
;	RET

	JP	Z,L0F03 & %FFFF
	RET


L112B:	EX	DE,HL
	ADD	HL,DE
	LD	C,(HL)
	LD	B,00
	LD	HL,0Ch
	ADD	HL,DE
	LD	A,(HL)
	RRCA
	AND	A,80h
	ADD	A,C
	LD	C,A
	LD	A,0
	ADC	A,B
	LD	B,A
	LD	A,(HL)
	RRCA
	AND	A,0Fh
	ADD	A,B
	LD	B,A
	LD	HL,0Eh
	ADD	HL,DE
	LD	A,(HL)
	ADD	A,A
	ADD	A,A
	ADD	A,A
	ADD	A,A
	OR	A,A
	ADD	A,B
	LD	B,A
	PUSH	AF
	LD	A,(HL)
	RRA
	RRA
	RRA
	RRA
	AND	A,03
	LD	L,A
	POP	AF
	LD	A,00
	ADC	A,L
	RET



L115E:	CALL	RANDOM$RECORD$BASE & %FFFF
	PUSH	HL
	LD	(HL),D
	INC	HL
	LD	(HL),D
	INC	HL
	LD	(HL),D
	LD	C,12
	CALL	SEARCH & %FFFF

L116C:	JR	Z,L1196
	CALL	PNTDIR & %FFFF
	LD	DE,0Fh
	CALL	L112B & %FFFF
	POP	HL
	PUSH	HL
	LD	E,A
	LD	A,C
	SUB	A,(HL)
	INC	HL
	LD	A,B
	SBC	A,(HL)
	INC	HL
	LD	A,E
	SBC	A,(HL)
	JR	C,$F

	LD	(HL),E
	DEC	HL
	LD	(HL),B
	DEC	HL
	LD	(HL),C

$$:	CALL	SEARCH01 & %FFFF
	LD	A,00
	LD	(Address_Returned & %FFFF),A
	JR	L116C			;investigate


L1196:	POP	HL
	RET


SETRND:	EX	DE,HL
	LD	DE,20h
	CALL	L112B & %FFFF
	LD	HL,21h
	ADD	HL,DE
	LD	(HL),C
	INC	HL
	LD	(HL),B
	INC	HL
	LD	(HL),A
	RET


L11A9:	LD	HL,Current_Selected_Disk & %FFFF
	LD	A,(HL)
	PUSH	AF
	LD	(HL),E
	CALL	DISKID$TEST & %FFFF
	POP	AF
	LD	(Current_Selected_Disk & %FFFF),A
	RET


CHECK$SELECT$ACTIVE:
	LD	A,0FFh
	LD	(Sel_Err_Flag_F27_F31 & %FFFF),A
	CALL	DISKID$TEST & %FFFF
	XOR	A,A
	LD	(Sel_Err_Flag_F27_F31 & %FFFF),A
	RET


DISKID$TEST:
	LD	A,(Current_Selected_Disk & %FFFF)
	LD	HL,Current_Disk & %FFFF
	CP	A,(HL)
	JR	Z,L1214

	LD	HL,(DriveLoginVector & %FFFF)
	CALL	SET$DRIVE$VECTOR & %FFFF
	LD	E,A
	PUSH	DE
	CALL	Select_Disk & %FFFF
	POP	HL
	CALL	Z,SET$SELECT$ERROR & %FFFF
	LD	A,L
	OR	A,A
	JR	Z,$F

	LD	HL,(Removable_Log_In_Disks & %FFFF)
	CALL	SET$DRIVE$VECTOR & %FFFF
	LD	(Removable_Drv_Type & %FFFF),A
	RET


$$:	LD	HL,(DriveLoginVector & %FFFF)
	LD	C,L
	LD	B,H
	CALL	SETDBT & %FFFF
	LD	(DriveLoginVector & %FFFF),HL
	LD	HL,Checksum_Vec_Size +1 & %FFFF
	LD	A,(HL)
	RLA
	LD	A,00
	JR	C,$F

	LD	HL,(Removable_Log_In_Disks & %FFFF)
	LD	C,L
	LD	B,H
	CALL	SETDBT & %FFFF
	LD	(Removable_Log_In_Disks & %FFFF),HL
	LD	A,1

$$:	LD	(Removable_Drv_Type & %FFFF),A
	JP	SETUP$ALLOC & %FFFF



L1214:	INC	A
	JP	Z,SET$SELECT$ERROR & %FFFF
	RET



UPDATE$CURDSK:
	LD	A,(Low_Info_Flag & %FFFF)
	LD	(Current_Selected_Disk & %FFFF),A
	RET



L1220:	XOR	A,A
	LD	(FCB_High_Extent_Bits & %FFFF),A
	JR	L125E


;	PREPARE FCB AND DRIVE

PREPARE$FCB$AND$DRIVE:
	LD	A,80h	;SET ATTRIBUTE MASK
	LD	B,A	;INTO B
	DEC	A	;MAKE ASCII MASK
	LD	C,A	;INTO C
	LD	HL,(FCB_Pointer & %FFFF)	;PULL FCB INTO HL
	LD	DE,7	;INDEX TO NAME 7
	EX	DE,HL	;DE HAS FCB, HL INDEX
	ADD	HL,DE	;HL HAS NAME 7 ADDR
	LD	A,(HL)	;GET NAME 7 INTO ACC
	AND	A,B	;MASK WITH ATTRIB
	LD	(XFCB_ReadOnly_Flag & %FFFF),A	;SAVE RESULT
	LD	A,(HL)	;RECOVER NAME 7
	AND	A,C	;MASK ASCII TO STRIP ATTRIB 7
	LD	(HL),A	;BACK TO FCB
	INC	HL	;POINT NAME 8
	LD	DE,4	;READY FOR EXTENT #
	LD	A,(HL)	;GET NAME 8 INTO ACC
	AND	A,C	;MASK WITH ASCII
	CP	A,(HL)	;TEST WITH FCB
	LD	(HL),A	;RESTORE MASKED NAME 8 TO FCB
	LD	A,60h	;ACC HAS '
	JR	NZ,$F	;BRANCH IF ATTRIB 8 WAS SET

	ADD	HL,DE	;GET POINTER TO EXTENT #
	LD	A,0E0h	;ACC HAS 80H + '
	AND	A,(HL)	;MAKE EXTENT FLAG

$$:	LD	(FCB_High_Extent_Bits & %FFFF),A	;SET EXTENT PROCESS FLAG
	CALL	MASKEXT & %FFFF	;GET ACTUAL EXTENT
	CALL	Get_Record_Count & %FFFF	;GET EXT RECORD POINTER
	LD	A,(HL)	;GET EXT RECORD TO ACC
	AND	A,B	;TEST IF LAST RECORD
	JR	Z,L125E	;IF NOT BRANCH

	LD	A,(HL)	;GET THIS VALUE TO ACC
	AND	A,C	;MASK W/ASCII (RESET IT ?)
	LD	(HL),B	;MAKE IT LAST IN FCB

L125E:	LD	(Dir_Extent_Rec_Count & %FFFF),A
	LD	A,0FFh
	LD	(File_Reselection_Flag & %FFFF),A
	LD	HL,(FCB_Pointer & %FFFF)	;PICK UP FCB
	LD	A,(HL)	;GET DR FIELD
	AND	A,1Fh	;MASK FOR DRIVE CODE
	DEC	A	;TEST IT NOW
	LD	(Low_Info_Flag & %FFFF),A	;SAVE TESTED DRIVE CODE
	CP	A,0FFh	;WAS IT AUTO SELECT ?
	JR	Z,$F	;IF SO BRANCH

	LD	A,(Current_Selected_Disk & %FFFF)
	LD	(Old_Disk & %FFFF),A
	LD	A,(HL)	;GET BACK DRIVE CODE
	LD	(Drv_Specified_In_FCB & %FFFF),A	;SAVE IT HERE
	AND	A,0E0h	;MASK FOR USER
	LD	(HL),A	;INTO FCB
	CALL	UPDATE$CURDSK & %FFFF

$$:	CALL	DISKID$TEST & %FFFF
	LD	A,(Current_User_Nmbr & %FFFF)
	LD	HL,(FCB_Pointer & %FFFF)	;GET FCB POINTER
	OR	A,(HL)	;GET DRIVE FIELD
	LD	(HL),A	;SET USER IN IT
	RET



L1291:	CALL	GET$LABEL$FLAG & %FFFF
	AND	A,80h
	JR	NZ,$F
	RET


;	GET DIRECTORY LABEL FLAG

GET$LABEL$FLAG:
	LD	HL,(CurDrvLabelByteAdr & %FFFF)	;2134H
	LD	A,(HL)
	RET


$$:	RET	Z
	DEC	A
	CALL	NZ,L12AE & %FFFF
	RET	Z

L12A8:	POP	HL
	LD	A,7
	JP	ERROR$CODE$TOC & %FFFF



L12AE:	INC	HL
	LD	B,(HL)
	LD	A,B
	OR	A,A
	JR	NZ,L12C9

	LD	D,H
	LD	E,L
	INC	HL
	INC	HL
	LD	C,9

$$:	INC	HL
	LD	A,(HL)
	DEC	C
	RET	Z
	OR	A,A
	JR	Z,$B

	CP	A,20h
	JR	Z,$B

	EX	DE,HL

L12C9:	LD	DE,0Ah
	ADD	HL,DE
	EX	DE,HL
	LD	HL,(ResBDOS_Buffer & %FFFF)	;9
	LD	C,8
$$:	LD	A,(DE)
	XOR	A,B
	CP	(HL)
	JR	NZ,$F

	DEC	DE
	INC	HL
	DEC	C
	JR	NZ,$B
	RET



$$:	DEC	DE
	DEC	C
	JR	NZ,$B

	INC	DE
	CALL	L12F4 & %FFFF
	INC	A
	JR	NZ,L12EF

	INC	A
	RET


L12EF:	LD	C,8
	JP	COMPARE$STRINGS & %FFFF


L12F4:	LD	HL,(ReadyListRoot & %FFFF)
	LD	BC,0Eh
	JP	Patch00000 & %FFFF


L12FD:	LD	L,5
	JP	Z,L110B & %FFFF
	CALL	L1805 & %FFFF

L1305:	POP	BC
	POP	BC
	CALL	L069C & %FFFF
	JP	L1106 & %FFFF


L130D:	PUSH	HL
	LD	BC,8
	LD	DE,0Bh
	ADD	HL,DE
	EX	DE,HL
	LD	HL,(ResBDOS_Buffer & %FFFF)	;9

L1319:	XOR	A,A
	PUSH	AF
L131B:	LD	A,(HL)
	LD	(DE),A
	OR	A,A
	JR	Z,$F

	CP	A,20h
	JR	Z,$F

	INC	SP
	INC	SP
	PUSH	AF

$$:	ADD	A,B
	LD	B,A
	DEC	DE
	INC	HL
	DEC	C
	JR	NZ,L131B

	POP	AF
	OR	A,B
	POP	HL
	JR	NZ,$F

	LD	(HL),A

$$:	INC	DE
	LD	C,8

$$:	LD	A,(DE)
	XOR	A,B
	LD	(DE),A
	INC	DE
	DEC	C
	JR	NZ,$B

	INC	HL
	RET


L1345:	LD	B,00

L1347:	LD	HL,(FCB_Pointer & %FFFF)
	LD	A,(HL)
	PUSH	AF
	OR	A,10h
	LD	(HL),A
	LD	C,0Ch
	XOR	A,A
	CP	A,B
	JR	NZ,$F

	CALL	SEARCH & %FFFF
	JR	L135F


$$:	CALL	SEARCH01 & %FFFF

L135F:	LD	A,00
	LD	(Address_Returned & %FFFF),A
	LD	HL,(FCB_Pointer & %FFFF)
	POP	BC
	LD	(HL),B
	RET	Z

L136A:	CALL	PNTDIR & %FFFF	;06FAH
	EX	DE,HL
	LD	HL,0Ch
	ADD	HL,DE
	LD	A,(HL)
	AND	A,0E0h
	OR	A,01
	RET


L1378:	PUSH	HL
	LD	HL,(ResBDOS_Buffer & %FFFF)	;9
	ADD	HL,DE
	LD	(ResBDOS_Buffer & %FFFF),HL	;9
	POP	HL
	RET


L1382:	CALL	Set_C_Directory & %FFFF

	LD	BC,1014h

L1388:	PUSH	BC
	CALL	PNTDIR & %FFFF
;	EX	DE,HL
;	LD	HL,(FCB_Pointer & %FFFF)
;	EX	DE,HL

;	LD	A,(DE)	;FCB_Pointer
;	OR	A,B	;integrate mask
;	LD	(HL),A	;PNTDIR offset
;	INC	DE
;	INC	HL

		EX		DE,HL			;DE = PNTDIR offset
		LD		HL,(FCB_Pointer & %FFFF)
		LD		A,(HL)			;FCB_Pointer
		OR		A,B			;integrate mask
		LD		(DE),A			;DE = PNTDIR offset
		INC		DE
		INC		HL

;	LD	C,11
;	CALL	MOVE & %FFFF

		LD		BC,11
		LDIR
		EX		DE,HL			;these two registers need to be in place

	POP	BC
	INC	C

$$:	DEC	C
	RET	Z

	LD	(HL),00
	INC	HL
	JR	$B


L13A5:	CALL	L136A & %FFFF
	DEC	A

L13A9:	PUSH	HL
	CALL	NZ,L12AE & %FFFF
	POP	HL
	RET	Z

	JP	L12A8 & %FFFF



L13B2:	CALL	GET$LABEL$FLAG & %FFFF
	AND	A,80h
	RET	Z

	CALL	L1345 & %FFFF
$$:	RET	Z
	DEC	A
	CALL	NZ,L12AE & %FFFF
	RET	NZ

	LD	B,1
	CALL	L1347 & %FFFF
	JR	$B


L13C9:	LD	BC,18h
	JR	$F


L13CF:	LD	BC,1Ch


;	TIME STAMPING ?

$$:	PUSH	BC
;	CALL	INDEX$TO$TOD
	LD	HL,SystemData & %FFFF
	EX	DE,HL
	POP	BC
	CALL	PNTDIR & %FFFF
	ADD	HL,BC

	LD	A,B
	LD	BC,4
	EX	DE,HL
	LDIR
	EX	DE,HL
	LD	B,A			;in case B was of values
	RET


GET$DIR$RECORD:
	LD	HL,(Directory_Block_Save & %FFFF)
	LD	A,H
	OR	A,L
	JR	NZ,L13F5

	LD	A,(Block_Shift_Factor & %FFFF)
	ADD	A,2
	LD	C,A
	LD	HL,(Directory_Count_Save & %FFFF)


$$:	SRL	H
	RR	L					;SPINHL

	DEC	C
	JR	NZ,$B

L13F5:	ADD	HL,HL
	EX	DE,HL
	LD	HL,Directory_Count_Save & %FFFF
	LD	B,1
	LD	A,(Block_Mask & %FFFF)
	RLA
	OR	A,B
	RLA
	OR	A,B
	AND	A,(HL)
	LD	(Packed_D_Count & %FFFF),A
	LD	A,(Block_Shift_Factor & %FFFF)
	CP	A,7
	JR	NZ,$F

	INC	HL
	LD	A,(HL)
	AND	A,B
	JR	Z,$F

	LD	A,E
	OR	A,B
	LD	E,A

$$:	EX	DE,HL
	LD	(Packed_D_Count +1 & %FFFF),HL
	RET



Srch_Open_List:
	LD	HL,Open_Files_Root & %FFFF
	JR	LOCK$CHECK


L1423:	LD	HL,Locked_Files_Root & %FFFF
	JR	LOCK$CHECK


Srch_N_List:	LD	HL,(Current_Lock_List_Ptr & %FFFF)

LOCK$CHECK:
	LD	(Previous_Lock_List_Ptr & %FFFF),HL
L142F:	LD	E,(HL)
	INC	HL
	LD	D,(HL)
	EX	DE,HL
	LD	A,L
	OR	A,H
	JR	Z,L1463

	XOR	A,A
	CP	A,B
	JR	Z,L146A

	INC	HL
	INC	HL
	LD	DE,Current_Disk & %FFFF
	LD	A,(HL)
	AND	A,0Fh
	LD	C,A
	LD	A,(DE)
	SUB	A,C
	JR	NZ,L1465

	LD	A,B
	DEC	A
	JR	Z,L1468

	LD	C,B
	PUSH	HL
	INC	DE
	INC	HL
	CALL	COMPARE$STRINGS & %FFFF
	POP	HL
	JR	Z,L1468

$$:	DEC	HL
	DEC	HL
	LD	(Previous_Lock_List_Ptr & %FFFF),HL
	JR	L142F


L1463:	INC	A
	RET



L1465:	JR	NC,$B

L1468:	DEC	HL
	DEC	HL

L146A:	LD	(Current_Lock_List_Ptr & %FFFF),HL
	RET



Delete_Item:	DI
	PUSH	DE
	PUSH	HL
	LD	E,(HL)
	INC	HL
	LD	D,(HL)
	LD	HL,(Previous_Lock_List_Ptr & %FFFF)
	LD	(Current_Lock_List_Ptr & %FFFF),HL
	LD	(HL),E
	INC	HL
	LD	(HL),D
	LD	HL,(Lock_List_Pointer & %FFFF)
	EX	DE,HL
	POP	HL
	LD	(Lock_List_Pointer & %FFFF),HL
	LD	(HL),E
	INC	HL
	LD	(HL),D
	POP	DE
	EI
	RET


;	UPDATE LOCK LIST BASE

UPDATE$LOCK$BASE:
	LD	HL,(Lock_List_Pointer & %FFFF)	;GET CURRENT
	LD	A,L	;CHECK IT
	OR	A,H
	RET	Z	;RETURN NO MORE FREE

	PUSH	DE	;SAVE DE
	PUSH	HL	;AND HL
	LD	(Current_Lock_List_Ptr & %FFFF),HL	;SAVE BASE HERE
	LD	E,(HL)	;GET LO TO E
	INC	HL
	LD	D,(HL)	;HI TO D
	EX	DE,HL	;DE = NEXT POINTER
	LD	(Lock_List_Pointer & %FFFF),HL	;SAVED HERE
	LD	HL,(Previous_Lock_List_Ptr & %FFFF)	;GET XX
	LD	E,(HL)	;LO TO E
	INC	HL
	LD	D,(HL)	;HI TO D
	POP	HL	;RECOVER FIRST LOCK BASE
	LD	(HL),E	;LOW TO FIRST ENTRY
	INC	HL
	LD	(HL),D	;HI TO NEXT ENTRY
	DEC	HL	;BACK TO LO
	EX	DE,HL	;DE HAS LOW ENTRY POINT, HL HAS LAST XX
	LD	HL,(Previous_Lock_List_Ptr & %FFFF)	;GET XX
	LD	(HL),E	;UPDATE ENTRY LO
	INC	HL
	LD	(HL),D	;AND HI
	EX	DE,HL	;HL HAS LOW ENTRY
	POP	DE	;RESTORE DE
	RET



L14B2:	INC	HL
	INC	HL
	LD	B,A
	LD	DE,Current_Disk & %FFFF
	LD	A,(DE)
	OR	A,B
	LD	(HL),A
	INC	HL
	INC	DE
;	LD	C,5
;	CALL	MOVE & %FFFF

		LD		A,B
		LD		BC,5
		EX		DE,HL
		LDIR
		EX		DE,HL
		LD		B,A			;in case B was of value

	XOR	A,A
	LD	(HL),A
	INC	HL
	LD	(HL),A
	RET


;	SET CHECKSUM FLAG #1

SET$DCNT0$HIGH:
	LD	A,0FFh
	LD	(Directory_Count_Save +1 & %FFFF),A
	RET


;	eouuu! self-modifying code

L14CD:	LD	A,0C9h
	LD	(L1503 & %FFFF),A
	JR	$F


L14D5:	XOR	A
	LD	(L1503 & %FFFF),A

$$:	LD	DE,Directory_Counter & %FFFF
	LD	HL,Directory_Count_Save & %FFFF
;	LD	C,4
;	CALL	MOVE & %FFFF

		LD		A,B
		LD		BC,4
		EX		DE,HL
		LDIR
		EX		DE,HL
		LD		B,A			;in case B was of value

	CALL	GET$DIR$RECORD & %FFFF	;13E1H
	LD	B,3
	CALL	Srch_Open_List & %FFFF	;141DH
	RET	NZ

	NOP
	INC	HL
	INC	HL
	CALL	Test_CmpMode_Bit & %FFFF
	CALL	Patch3 & %FFFF
	DEC	HL
	DEC	HL
	PUSH	HL
	CALL	L17ED & %FFFF
	EX	(SP),HL
	JP	NZ,OpenX06 & %FFFF

	CALL	Patch13 & %FFFF

L1503:	NOP						;part of a self-modifying scheme. don't remove the NOP!

	CALL	Patch14 & %FFFF
	LD	A,(PD_MultiSector_Count & %FFFF)

L150A:	ADD	A,16
	JR	Z,L150A					;16 gets added with each pass through. If zero, then it becomes 16.

	LD	(PD_MultiSector_Count & %FFFF),A
;	PUSH	AF
;	LD	HL,(ReadyListRoot & %FFFF)
;	LD	BC,33h
;	ADD	HL,BC
;	POP	AF
;	LD	(HL),A

	LD	(IX +PD_PD_count),A
	RET


XremoveFiles:LD	HL,(Current_Lock_List_Ptr & %FFFF)
	PUSH	HL
	LD	HL,(Previous_Lock_List_Ptr & %FFFF)
	PUSH	HL
	LD	D,B
	LD	E,C
	LD	HL,Open_Files_Root & %FFFF
	LD	(Current_Lock_List_Ptr & %FFFF),HL

$$:	LD	B,00
	PUSH	DE
	CALL	Srch_N_List & %FFFF
	POP	DE
	JR	NZ,$F

	LD	BC,6
	CALL	L1632 & %FFFF
	JR	NZ,$B

	INC	HL
	INC	HL
	LD	A,(HL)
	OR	A,10h
	LD	(HL),A
	LD	(Deleted_Files_Flag & %FFFF),A
	JR	$B


$$:	POP	HL
	LD	(Previous_Lock_List_Ptr & %FFFF),HL
	POP	HL
	LD	(Current_Lock_List_Ptr & %FFFF),HL
	RET



Delete$Files:LD	HL,Open_Files_Root & %FFFF
	LD	(Current_Lock_List_Ptr & %FFFF),HL
$$:	LD	B,00
	CALL	Srch_N_List & %FFFF
	RET	NZ

	INC	HL
	INC	HL
	LD	A,(HL)
	AND	A,10h
	JR	Z,$B

	DEC	HL
	DEC	HL
	CALL	L15F6 & %FFFF
	CALL	Delete_Item & %FFFF
	JR	$B


L1574:	LD	HL,Flush_Drv_Vec_Flag	 & %FFFF
	LD	A,(HL)
	OR	A,A
	RET	NZ

	INC	(HL)

L157B:	LD	HL,Open_Files_Root & %FFFF
	LD	(Current_Lock_List_Ptr & %FFFF),HL

$$:	LD	B,1
	CALL	Srch_N_List & %FFFF
	RET	NZ

	PUSH	HL
	CALL	L15F6 & %FFFF
	CALL	Delete_Item & %FFFF
	POP	HL
	LD	DE,6
	ADD	HL,DE
	LD	E,(HL)
	INC	HL
	LD	D,(HL)
	LD	HL,33h
	ADD	HL,DE
	LD	A,(HL)
	AND	A,01
	JR	NZ,$B

	LD	A,(HL)
	OR	A,01
	LD	(HL),A
	LD	HL,(Process_Descriptor_Adr & %FFFF)
	LD	C,2
	CALL	COMPARE$STRINGS & %FFFF
	JR	NZ,$B

	LD	A,(PD_MultiSector_Count & %FFFF)
	ADD	A,10h
	LD	(PD_MultiSector_Count & %FFFF),A
	JR	$B


Free_Files:	LD	HL,(Process_Descriptor_Adr & %FFFF)
		EX	DE,HL
		LD	HL,Open_Files_Root & %FFFF
		LD	(Current_Lock_List_Ptr & %FFFF),HL

L15C4:	LD	A,(Sequential_IO_Flag & %FFFF)
	LD	B,A
	PUSH	DE
	CALL	Srch_N_List & %FFFF
	POP	DE
	RET	NZ
	LD	BC,6
	CALL	L1632 & %FFFF
	JR	NZ,L15C4

	PUSH	HL
	INC	HL
	INC	HL
	INC	HL
	CALL	CHKCNT0 & %FFFF
	JR	NZ,L15E7

	CALL	CHKCNT0 & %FFFF
	JR	Z,L15EC

L15E7:	LD	A,0FFh
	LD	(Directory_Location_Flag & %FFFF),A

L15EC:	POP	HL
	CALL	L15F6 & %FFFF
	CALL	Delete_Item & %FFFF
	JR	L15C4


L15F6:	LD	(Locked_File_ID & %FFFF),HL
	INC	HL
	INC	HL
	LD	A,(HL)
	AND	A,40h
	JR	Z,L162E

	PUSH	DE
	LD	HL,(Previous_Lock_List_Ptr & %FFFF)
	PUSH	HL
	LD	HL,(Locked_File_ID & %FFFF)
	EX	DE,HL
	LD	HL,Locked_Files_Root & %FFFF
	LD	(Current_Lock_List_Ptr & %FFFF),HL
$$:	LD	B,00
	PUSH	DE
	CALL	Srch_N_List & %FFFF
	POP	DE
	JR	NZ,$F

	LD	BC,8
	CALL	L1632 & %FFFF
	JR	NZ,$B

	CALL	Delete_Item & %FFFF
	JR	$B


$$:	POP	HL
	LD	(Previous_Lock_List_Ptr & %FFFF),HL
	POP	DE

L162E:	LD	HL,(Locked_File_ID & %FFFF)
	RET



L1632:	PUSH	HL
	ADD	HL,BC
	LD	A,(HL)
	INC	HL
	LD	H,(HL)
	SUB	A,E
	JR	NZ,$F

	LD	A,H
	SUB	A,D

$$:	POP	HL
	RET



L163F:	LD	B,1
	CALL	Srch_Open_List & %FFFF
	DI
	CALL	UPDATE$LOCK$BASE & %FFFF
	LD	A,(Attributes & %FFFF)
	CALL	L14B2 & %FFFF
	EI
	RET



L1650:	XOR	A,A
	LD	(Locked_File_Count & %FFFF),A
	LD	HL,(Process_Descriptor_Adr & %FFFF)
	EX	DE,HL
	LD	HL,Open_Files_Root & %FFFF
	LD	(Current_Lock_List_Ptr & %FFFF),HL
$$:	LD	B,00
	PUSH	DE
	CALL	Srch_N_List & %FFFF

	POP	DE
	JR	NZ,$F

	LD	BC,6
	CALL	L1632 & %FFFF
	JR	NZ,$B

	LD	A,(Locked_File_Count & %FFFF)
	INC	A
	LD	(Locked_File_Count & %FFFF),A
	JR	$B



$$:	LD	HL,MAX$FILES$PER$PROC & %FFFF
	LD	A,(Locked_File_Count & %FFFF)
	RET


L1682:	XOR	A,A
	LD	(Locked_File_Count & %FFFF),A
	EX	DE,HL
	LD	HL,Locked_Files_Root & %FFFF
	LD	(Current_Lock_List_Ptr & %FFFF),HL

$$:	LD	B,00
	PUSH	DE
	CALL	Srch_N_List & %FFFF
	POP	DE
	RET	NZ

	LD	BC,8
	CALL	L1632 & %FFFF
	JR	NZ,$B

	LD	A,(Locked_File_Count & %FFFF)
	INC	A
	LD	(Locked_File_Count & %FFFF),A
	JR	$B

L16A8:	LD	A,(MultiSector_Count & %FFFF)
	LD	E,A
	LD	D,00
	LD	HL,Lock_List_Pointer & %FFFF
	LD	(Current_Lock_List_Ptr & %FFFF),HL

$$:	LD	B,00
	PUSH	DE
	CALL	Srch_N_List & %FFFF
	POP	DE
	JR	NZ,$F

	INC	D
	LD	A,D
	SUB	A,E
	JR	C,$B

	RET


$$:	POP	HL
	LD	A,0Eh
	JP	SAVE$STATUS & %FFFF


L16CB:	CALL	PREPARE$FCB$AND$DRIVE & %FFFF
	CALL	FCB$CHECKSUMING & %FFFF
	CALL	Test_Unlocked & %FFFF
	RET	Z

	LD	HL,(ResBDOS_Buffer & %FFFF)
	LD	E,(HL)
	INC	HL
	LD	D,(HL)
	EX	DE,HL
	INC	HL
	INC	HL
	LD	A,(HL)
	LD	B,A
	LD	A,(Current_Disk & %FFFF)
	SUB	A,B
	AND	0Fh
	JR	NZ,L1759

	LD	A,B
	AND	A,40h
	JR	Z,L1759

	DEC	HL
	DEC	HL
	LD	(Locked_File_ID & %FFFF),HL
	LD	A,(Lock_Unlock_F42_F43 & %FFFF)
	INC	A
	JR	NZ,L1713

	CALL	L1682 & %FFFF
	LD	A,(Locked_File_Count & %FFFF)
	LD	B,A
	LD	A,(MultiSector_Count & %FFFF)
	ADD	A,B
	LD	B,A
	LD	A,(MAX$LOCKED$RECORDS & %FFFF)
	CP	A,B
	LD	A,0Ch
	JP	C,SAVE$STATUS & %FFFF
	CALL	L16A8 & %FFFF

L1713:	CALL	Ran_Rec_To_Local & %FFFF
	LD	HL,L175E & %FFFF
	PUSH	HL
	LD	A,(MultiSector_Count & %FFFF)
L171D:	PUSH	AF
	CALL	L1762 & %FFFF
	LD	A,(Lock_Unlock_F42_F43 & %FFFF)
	INC	A
	JR	NZ,$F

	CALL	L17AB & %FFFF

$$:	POP	AF
	DEC	A
	JR	Z,$F

	CALL	UPDATE$RANDOM$RECORD & %FFFF
	JR	L171D


$$:	CALL	RANDOM$RECORD$FILL & %FFFF
	LD	A,(MultiSector_Count & %FFFF)
L173C:	PUSH	AF
	CALL	L1762 & %FFFF
	LD	A,(Lock_Unlock_F42_F43 & %FFFF)
	INC	A
	JR	NZ,L174D

	CALL	L17BE & %FFFF
	JR	$F


L174D:	CALL	L17D8 & %FFFF

$$:	POP	AF
	DEC	A
	RET	Z

	CALL	UPDATE$RANDOM$RECORD & %FFFF
	JR	L173C


L1759:	LD	A,0Dh
	JP	SAVE$STATUS & %FFFF



L175E:	JP	RANDOM$RECORD$FILL & %FFFF



L1762:
;	LD	HL,0000
;	ADD	HL,SP
;	LD	(Lock_SP & %FFFF),HL
	LD	(Lock_SP & %FFFF),SP

	LD	HL,Lock_Shell & %FFFF
	LD	C,0FFh
	LD	(HL),C
	PUSH	HL
	CALL	L1062 & %FFFF
	POP	HL
	INC	(HL)
	CALL	FIXEXT & %FFFF
	LD	HL,(Address_Returned & %FFFF)
	LD	A,L
	OR	A,A
	JR	NZ,$F

	CALL	Patch11 & %FFFF
	CALL	Patch12 & %FFFF
	JR	Z,$F

	CALL	Patch11 & %FFFF
	JR	$F

;	RET


L1790:	XOR	A,A
	LD	(Lock_Shell & %FFFF),A
;	EX	DE,HL
;	LD	HL,(Lock_SP & %FFFF)
;	LD	SP,HL
;	EX	DE,HL

	LD	SP,(Lock_SP & %FFFF)


$$:	POP	DE
	POP	BC
	LD	A,(MultiSector_Count & %FFFF)
	SUB	A,B
	ADD	A,A
	ADD	A,A
	ADD	A,A
	ADD	A,A
	OR	H
	LD	H,A
	LD	B,A
	LD	(Address_Returned & %FFFF),HL
	RET


L17AB:	CALL	Current_Actual_Rec$SAVE & %FFFF
	LD	B,3
	CALL	L1423 & %FFFF
	RET	NZ

	CALL	L17ED & %FFFF
	RET	Z

	LD	HL,8
	JR	$B



L17BE:	CALL	Current_Actual_Rec$SAVE & %FFFF
	LD	B,1
	CALL	L1423 & %FFFF
	DI
	CALL	UPDATE$LOCK$BASE & %FFFF
	XOR	A,A
	CALL	L14B2 & %FFFF
	EX	DE,HL
	LD	HL,(Locked_File_ID & %FFFF)
	EX	DE,HL
	LD	(HL),D
	DEC	HL
	LD	(HL),E
	EI
	RET


L17D8:	CALL	Current_Actual_Rec$SAVE & %FFFF
	LD	B,5
	CALL	L1423 & %FFFF
	RET	NZ

$$:	CALL	Delete_Item & %FFFF
	LD	B,5
	CALL	Srch_N_List & %FFFF
	RET	NZ

	JR	$B


L17ED:	LD	DE,6
	ADD	HL,DE
	NOP
	LD	DE,Process_Descriptor_Adr & %FFFF
	LD	C,2
	JP	COMPARE$STRINGS & %FFFF

 
;	CURRENT RECORD SAVE ROUTINE

Current_Actual_Rec$SAVE:
;	LD	DE,Current_Actual_Rec & %FFFF
;	LD	HL,Packed_D_Count & %FFFF
;	LD	C,3
;	JP	MOVE & %FFFF
		LD		HL,Current_Actual_Rec & %FFFF
		LD		DE,Packed_D_Count & %FFFF
		LD		A,B
		LD		BC,3
		LDIR
		EX		DE,HL
		LD		B,A			;in case B was of values
		RET


L1805:	LD	DE,Empty_Directory_Count & %FFFF
	LD	HL,Directory_Count_Save & %FFFF
	LD	C,4
	OR	A,A

$$:	LD	A,(DE)
	SBC	A,(HL)
	INC	HL
	INC	DE
	DEC	C
	JR	NZ,$B

	RET	NC
	CALL	L0A67 & %FFFF
	CALL	Set_DirCnt_Eq_Emty_DirCnt & %FFFF
	LD	HL,Open_Files_Root & %FFFF
	LD	(Current_Lock_List_Ptr & %FFFF),HL

$$:	CALL	L0A67 & %FFFF
	CALL	GET$DIR$RECORD & %FFFF
	CALL	L0A67 & %FFFF
	LD	B,3
	CALL	Srch_N_List & %FFFF
	RET	NZ

	PUSH	HL
	CALL	GET$DIR$RECORD & %FFFF
	POP	HL
	INC	HL
	INC	HL
	INC	HL
	LD	DE,Packed_D_Count & %FFFF
;	LD	C,3
;	CALL	MOVE & %FFFF

		LD		A,B
		LD		BC,3
		EX		DE,HL
		LDIR
		EX		DE,HL
		LD		B,A			;in case B was of value
	JR	$B


L1845:	LD	A,L
	AND	A,E
	LD	L,A
	LD	A,H
	AND	A,D
	LD	H,A
	RET


WORK$Removable_Test_Vector: EX	DE,HL
	LD	A,(Current_Disk & %FFFF)
	LD	B,A
	LD	HL,1

	OR	A,A
	JR	Z,$F					;don't spin if count=0

SpinHL1:ADD	HL,HL					;SPINBITH
	DJNZ	SpinHL1

$$:	LD	A,L
	CPL
	AND	A,E
	LD	E,A
	LD	A,H
	CPL
	AND	A,D
	LD	D,A
	EX	DE,HL
	RET



L1861:	LD	HL,0000
	LD	(New_tlog_vector & %FFFF),HL
	XOR	A,A
	LD	(Set_Read_Only_Flag & %FFFF),A
	LD	HL,(FCB_Pointer & %FFFF)


L186E:	EX	DE,HL
	LD	HL,(Open_Files_Root & %FFFF)
	LD	A,H
	OR	A,L
	RET	Z

	EX	DE,HL
	LD	A,(Current_Disk & %FFFF)
	PUSH	AF
	LD	B,00

$$:	LD	A,L
	RRA
	JR	C,L18A2

L1881:	SRL	H				;LD C,1
	RR	L				;SPINHL

	INC	B
	LD	A,H
	OR	A,L
	JR	NZ,$B

	POP	AF
	LD	(Current_Disk & %FFFF),A
	LD	HL,(New_tlog_vector & %FFFF)
	EX	DE,HL
	LD	HL,(Removable_Test_Vector & %FFFF)
	LD	A,L
	OR	A,E
	LD	L,A
	LD	A,H
	OR	A,D
	LD	H,A
	LD	(Removable_Test_Vector & %FFFF),HL
	INC	B
	RET


L18A2:	PUSH	BC
	PUSH	HL
	LD	A,B
	CALL	Patch8 & %FFFF
	LD	HL,(Removable_Log_In_Disks & %FFFF)
	CALL	Test_Vector1 & %FFFF
	PUSH	AF
	LD	HL,(Read_Only_Drv_Vec & %FFFF)
	LD	A,(Current_Disk & %FFFF)
	CALL	Test_Vector1 & %FFFF
	LD	B,A
	POP	HL
	LD	A,(Set_Read_Only_Flag & %FFFF)
	OR	A,B
	OR	A,H
	CALL	Patch9 & %FFFF
	LD	HL,Open_Files_Root & %FFFF
	LD	(Current_Lock_List_Ptr & %FFFF),HL
L18C8:	LD	B,1
	CALL	Srch_N_List & %FFFF
	JR	NZ,L1901

	LD	A,(Check_Disk & %FFFF)
	OR	A,A
	JR	Z,L18F6

	PUSH	HL
	CALL	L17ED & %FFFF
	JR	Z,$F

	POP	HL
	XOR	A,A
	EX	DE,HL
	JR	L1901


$$:	LD	HL,(New_tlog_vector & %FFFF)
	LD	B,H
	LD	C,L
	LD	A,(Current_Disk & %FFFF)
	CALL	SETVECBIT & %FFFF
	LD	(New_tlog_vector & %FFFF),HL
	POP	HL
	JR	L18C8


L18F6:	LD	HL,(FCB_Pointer & %FFFF)
	CALL	WORK$Removable_Test_Vector & %FFFF
	LD	(FCB_Pointer & %FFFF),HL
	OR	A,01

L1901:	POP	HL
	POP	BC
	JR	NZ,L1881

	POP	AF
	LD	(Current_Disk & %FFFF),A
	LD	A,B
	ADD	A,'A'
	LD	HL,6
	ADD	HL,DE
	LD	C,(HL)
	INC	HL
	LD	B,(HL)
	PUSH	AF
	;CALL	GET$EXTENDED$ERROR & %FFFF
	BIT		7,(IX +PD_name_4)

	POP	DE
	JR	NZ,$F

	LD	A,D
	PUSH	BC
	PUSH	AF
;	CALL	RLR##
;	LD	HL,(ReadyListRoot & %FFFF)
;	LD	DE,0Eh
;	ADD	HL,DE
;	LD	D,(HL)
	LD	D,(IX +PD_List_Console)		;needs research

	LD	BC,L195C & %FFFF

	CALL	GetProcessMsg & %FFFF
	POP	AF
	LD	C,A
	CALL	ConoutX & %FFFF
	LD	C,':'
	CALL	ConoutX & %FFFF
	LD	BC,L1978 & %FFFF
	CALL	GetProcessMsg & %FFFF
	POP	HL
	PUSH	HL
	LD	BC,0Eh
	ADD	HL,BC
	LD	A,(HL)
	ADD	A,'0'
	LD	C,A
	CALL	ConoutX & %FFFF
	LD	BC,L1982 & %FFFF
	CALL	GetProcessMsg & %FFFF
	POP	HL
	CALL	DsplyNm & %FFFF

$$:	POP	HL
	LD	HL,0FFFFh
	LD	(Address_Returned & %FFFF),HL
	RET



L195C:	db	0Dh,0Ah
	db	'Disk reset denied, Drive ',0
L1978:	db	' Console ',0
L1982:	db	' Program ',0



;	RETURN VERSION NUMBER

GETVER:	LD	HL,0130h	;0030H would be for CP/M Plus	;LOAD HL WITH O.S. VERSION
	JP	SAVE$RETURN$CODE & %FFFF


;	RESET DISK SYSTEM

RESET:	LD	HL,0FFFFh
	LD	(FCB_Pointer & %FFFF),HL
	CALL	L1861 & %FFFF
	JR	Z,L19A4

	CALL	L1E4B & %FFFF
	JR	L19B3



L19A4:	LD	HL,0000
	LD	(Read_Only_Drv_Vec & %FFFF),HL
	LD	(DriveLoginVector & %FFFF),HL
	LD	(Removable_Log_In_Disks & %FFFF),HL
	LD	(Removable_Test_Vector & %FFFF),HL


	external	MemSegTable

L19B3:	XOR	A,A
	LD	(Current_Selected_Disk & %FFFF),A
	DEC	A
	LD	(Current_Disk & %FFFF),A
	XOR	A,A
;	CALL	XgetMemSeg & %FFFF
	LD	A,(UserMemSeg & %FFFF)		;A = mem seg tbl index
	OR	A,A
	RET	Z

	INC	A
	RET	Z


;	CALL	GetRLRadr##
;	LD	HL,ReadyListRoot
;	LD	BC,91h
;	ADD	HL,BC
	LD	HL,MemSegTable & %FFFF
	ADD	A,A				;A = mem seg tbl index, x2
	ADD	A,A				;x4
	LD	E,A
	LD	D,00
	ADD	HL,DE
	LD	H,(HL)
	LD	L,80h
	JP	InternalSetDMAadr & %FFFF	;calculation: user bank base page +80h 


;	SELECT DRIVE

LOGIN:	CALL	UPDATE$CURDSK & %FFFF		;UPDATE ACTIVE DRIVE
	CALL	DISKID$TEST & %FFFF		;MAKE SURE IT IS VALID
;	CALL	RLR##	;GET PD
;	LD	HL,(ReadyListRoot & %FFFF)
;	LD	BC,PD_Drive_User		;16h INDEX TO DRIVE/USER CODE
;	ADD	HL,BC				;MAKE IT
;	LD	A,(HL)				;GET VALUE

;	LD		IX,(ReadyListRoot & %FFFF)	;seems not to be needed

	LD		A,%0F			;MASK OUT DRIVE, JUST GET USER
	AND		A,(IX +PD_Drive_User)	;*1*	
	RRCA					;PUT INTO HI NIBBLE
	RRCA
	RRCA
	RRCA
	LD		B,A			;SAVE IN B
	LD		A,(Current_Selected_Disk & %FFFF)	;GET ACTIVE DRIVE BACK
	OR		A,B			;SET USER CODE
	RRCA					;REVERSE AGAIN
	RRCA
	RRCA
	RRCA
;	LD	(HL),A			
	LD		(IX +PD_Drive_User),A	;SET IN PD
	RET


;	OPEN FILE

OPEN:	CALL	ZS2 & %FFFF
	CALL	PREPARE$FCB$AND$DRIVE & %FFFF
	XOR	A,A
	LD	(Lock_Unlock_F42_F43 & %FFFF),A
	CALL	SET$DCNT0$HIGH & %FFFF
	LD	HL,L1A20 & %FFFF
	PUSH	HL
	LD	A,0C9h
	LD	(FCB$CHK$RETURN & %FFFF),A
	CALL	FCB$CHK$EXIT & %FFFF
	POP	HL
	LD	A,(FCB_High_Extent_Bits & %FFFF)
	CP	A,60h
	JR	NZ,L1A20

	CALL	Drv_To_Home & %FFFF
	CALL	SETCNT & %FFFF
	JR	L1A80



L1A20:	LD	HL,(FCB_Pointer & %FFFF)
	LD	A,(Current_User_Nmbr & %FFFF)
	LD	(HL),A
	CALL	SET$DCNT0$HIGH & %FFFF
	CALL	Reset_ChkSum_FCB & %FFFF
	CALL	CHECK$QMARK$INFCB & %FFFF
	CALL	Get_FCB_Attributes & %FFFF
	AND	A,0C0h
	CP	A,0C0h
	JR	NZ,$F

	AND	A,40h


$$:	LD	(FCB_High_Extent_Bits & %FFFF),A
	LD	B,A
	OR	A,A
	RRA
	JR	NZ,$F

	LD	A,80h

$$:	LD	(Attributes & %FFFF),A
	LD	A,B
	AND	A,80h
	JR	NZ,$F

	LD	A,(Current_User_Nmbr & %FFFF)
	OR	A,A
	JR	Z,$F

	LD	A,0FEh
	LD	(Empty_Directory_Count +1 & %FFFF),A
	INC	A
	LD	(Srch_User_0_File_Open & %FFFF),A
	LD	(Count_0_Save +1 & %FFFF),A

$$:	CALL	L0C43 & %FFFF
	CALL	L1A94 & %FFFF
	LD	HL,Srch_User_0_File_Open & %FFFF
	CP	A,(HL)
	RET	Z

	LD	(HL),A
	LD	A,(Empty_Directory_Count +1 & %FFFF)
	CP	A,0FEh
	RET	Z

	CALL	L0A67 & %FFFF
	CALL	Set_Dir_Cnt_Dir_Blk & %FFFF
	LD	A,60h
	LD	(FCB_High_Extent_Bits & %FFFF),A

L1A80:	LD	HL,(FCB_Pointer & %FFFF)
	LD	(HL),00
	LD	C,0Fh
	CALL	SEACH$PREP & %FFFF
	CALL	SEARCH01 & %FFFF
	CALL	L0C48 & %FFFF		;investigate
	CALL	L1A94 & %FFFF
	RET		;	RET

L1A94:	CALL	CHKCNT & %FFFF
	RET	Z

	POP	HL
	LD	A,(FCB_High_Extent_Bits & %FFFF)
	CP	A,60h
	JR	Z,L1AB8

	OR	A,A
	JR	NZ,$F

	LD	HL,(FCB_Pointer & %FFFF)
	OR	(HL)
	JR	NZ,$F
	CALL	CHECK$RO$BIT & %FFFF
	JR	NC,$F

	INC	HL
	LD	A,(HL)
	RLA
	JR	NC,$F

L1AB8:	LD	A,20h
	LD	(Attributes & %FFFF),A
	LD	HL,(FCB_Pointer & %FFFF)
	LD	DE,0Ah
	ADD	HL,DE
	LD	A,(HL)
	AND	A,80h
	JR	NZ,$F

	LD	(FCB_High_Extent_Bits & %FFFF),A
	JP	PRESET$STATUS$CODE & %FFFF


$$:	CALL	Reset_ChkSum_FCB & %FFFF
	CALL	GET$LABEL$FLAG & %FFFF
	OR	A,A
	JR	Z,L1AFE

	PUSH	AF
	CALL	L1345 & %FFFF
	POP	BC
	AND	0C0h
	JR	Z,L1AFE

	LD	C,A
	LD	A,B
	AND	80h
	JR	Z,L1AFE
	PUSH	BC
	CALL	L12AE & %FFFF
	POP	BC
	JR	Z,L1AFE

	LD	A,C
	AND	40h
	CALL	Z,L12A8 & %FFFF
	LD	A,80h
	LD	(XFCB_ReadOnly_Flag & %FFFF),A

L1AFE:	CALL	Patch1 & %FFFF
	LD	B,3
	CALL	Srch_Open_List & %FFFF
	JR	Z,L1B28

L1B09:	LD	HL,(Lock_List_Pointer & %FFFF)
	LD	A,L
	OR	A,H
	JR	NZ,L1B16

L1B11:	LD	A,0Bh
	JP	ERROR$CODE$TOC & %FFFF


L1B16:	CALL	L1650 & %FFFF
	SUB	A,(HL)
	JR	C,L1B22

L1B1D:	LD	A,0Ah
	JP	ERROR$CODE$TOC & %FFFF


L1B22:	CALL	L163F & %FFFF
	JR	L1B64


L1B28:	INC	HL
	INC	HL
	LD	A,(Attributes & %FFFF)
	OR	A,(HL)
	CP	A,(HL)
	JR	NZ,OpenX06

	AND	A,80h
	JR	NZ,L1B57

	LD	HL,(Previous_Lock_List_Ptr & %FFFF)
	LD	(Current_Lock_List_Ptr & %FFFF),HL
	LD	B,5
	CALL	Srch_N_List & %FFFF
	JR	NZ,L1B09

L1B45:	LD	DE,8
	ADD	HL,DE
	INC	(HL)
	JR	NZ,L1B64

	INC	HL
	INC	(HL)
	JR	L1B64


OpenX06:	LD	A,5
	JP	ERROR$CODE$TOC & %FFFF


L1B57:	DEC	HL
	DEC	HL
	PUSH	HL
	CALL	L17ED & %FFFF
	POP	HL
	JR	NZ,OpenX06

	JR	L1B45


L1B64:	LD	A,(Attributes & %FFFF)
	AND	A,40h
	JR	Z,L1B77

	CALL	RANDOM$RECORD$BASE & %FFFF
	LD	DE,Current_Lock_List_Ptr & %FFFF
;	LD	C,2
;	CALL	MOVE & %FFFF

		LD		A,B
		LD		BC,2
		EX		DE,HL
		LDIR
		EX		DE,HL
		LD		B,A			;in case B was of values

L1B77:	CALL	L069C & %FFFF
	LD	A,(Lock_Unlock_F42_F43 & %FFFF)
	OR	A,A
	RET	NZ

	CALL	GET$LABEL$FLAG & %FFFF
	AND	A,40h
	RET	Z

	CALL	CHKCNT & %FFFF
	RET	Z
	CALL	ISRO & %FFFF
	RET	NZ
L1B8D:	CALL	L13C9 & %FFFF
	JP	GET$AND$WRT$DIRSEC & %FFFF


;	CLOSE FILE

CLOSE:	CALL	PREPARE$FCB$AND$DRIVE & %FFFF
	CALL	Get_FCB_Attributes & %FFFF
	LD	(Attributes & %FFFF),A
	LD	HL,L1BBA & %FFFF
	PUSH	HL
	LD	A,0C9h
	LD	(FCB$CHK$RETURN & %FFFF),A
	CALL	FCB$CHK$EXIT & %FFFF
	POP	HL
Close_000:	CALL	SET$DCNT0$HIGH & %FFFF
	CALL	GETS2 & %FFFF
	AND	A,80h
	JR	NZ,L1BBF

	CALL	L0CA2 & %FFFF
	JR	L1BC7


L1BBA:	LD	A,6
	JP	Patch5 & %FFFF


L1BBF:	LD	A,0FFh
	LD	(Do_Not_Close_File & %FFFF),A
	CALL	L0CB3 & %FFFF

L1BC7:	LD	A,(Address_Returned & %FFFF)
	INC	A
	RET	Z
	CALL	FLUSH & %FFFF
	LD	A,(Attributes & %FFFF)
	AND	A,80h
	RET	NZ

	CALL	GET$DIR$RECORD & %FFFF
	LD	B,5
	CALL	Srch_Open_List & %FFFF
	JR	NZ,Close_03

	CALL	Test_CmpMode_Bit & %FFFF
	RLA
	RLA
	JR	C,Close_03

	PUSH	HL
	LD	DE,8
	ADD	HL,DE
;	LD	C,(HL)
;	INC	HL
;	LD	B,(HL)
;	DEC	BC
;	LD	(HL),B
;	DEC	HL
;	LD	(HL),C
	LD	BC,(HL)
	DEC	BC
	LD	(HL),BC

	POP	DE
	INC	B
	JR	NZ,Close_03

	CALL	Patch4 & %FFFF
	CALL	Delete_Item & %FFFF
	CALL	Test_Unlocked & %FFFF
	JR	Z,Close_03

	LD	HL,(Locked_File_ID & %FFFF)
	CALL	L15F6 & %FFFF

Close_03:	CALL	GETS2 & %FFFF
	AND	A,40h
	RET	Z

	CALL	GET$LABEL$FLAG & %FFFF
	AND	A,20h
	RET	Z

	CALL	L1345 & %FFFF
	RET	Z

	CALL	L13CF & %FFFF
	JP	GET$AND$WRT$DIRSEC & %FFFF


;	SEARCH FOR FIRST

SEAR1:	EX	DE,HL
	XOR	A
L1C23:	PUSH	AF
	LD	A,(HL)
	CP	A,'?'
	JR	NZ,L1C32

	CALL	DISKID$TEST & %FFFF
	LD	C,0
	JR	L1C46


L1C32:	CALL	GETEX & %FFFF
	LD	A,(HL)
	CP	A,'?'
	JR	Z,L1C41

	CALL	MASKEXT & %FFFF
	CALL	ZS2 & %FFFF

L1C41:	CALL	L1220 & %FFFF
	LD	C,0Fh

L1C46:	POP	AF
	JP	NZ,SEARCH01 & %FFFF
	JP	SEARCH & %FFFF


;	SEARCH FOR NEXT

SEARN:	EX	DE,HL
	LD	(Search_Address & %FFFF),HL
	OR	A,01
	JR	L1C23


;	DELETE FILE

DELETE:	CALL	L1220 & %FFFF
	JP	L0AC8 & %FFFF


;	READ SEQUENTIAL

READ:	CALL	PREPARE$FCB$AND$DRIVE & %FFFF
	CALL	Patch6 & %FFFF
	JP	L0E78 & %FFFF


;	WRITE SEQUENTIAL

WRITE:	CALL	PREPARE$FCB$AND$DRIVE & %FFFF
	CALL	Patch6 & %FFFF
	JP	L0EFE & %FFFF


;	MAKE FILE

CREATE:	CALL	Get_FCB_Attributes & %FFFF
	LD	(Attributes & %FFFF),A
	XOR	A,A
	LD	(FCB_Exists_Flag & %FFFF),A
	CALL	MASKEXT & %FFFF
	CALL	ZS2 & %FFFF
	CALL	PREPARE$FCB$AND$DRIVE & %FFFF
	CALL	Reset_ChkSum_FCB & %FFFF
	CALL	CHECK$QMARK$INFCB & %FFFF
	CALL	Set_Empty_Dir_Cnt & %FFFF
	CALL	SET$DCNT0$HIGH & %FFFF
	CALL	L0C43 & %FFFF
	CALL	Reset_ChkSum_FCB & %FFFF
	CALL	CHKCNT & %FFFF
	JP	NZ,L1D83 & %FFFF

	LD	A,(Attributes & %FFFF)
	AND	A,80h
	RRCA
	JR	NZ,L1CA4

	LD	A,80h

L1CA4:	CALL	Patch2 & %FFFF
	LD	A,(Directory_Count_Save +1 & %FFFF)
	INC	A
	JR	Z,L1CB9

	CALL	GET$DIR$RECORD & %FFFF
	LD	B,3
	CALL	Srch_Open_List & %FFFF
	JR	Z,L1CC4

L1CB9:	LD	HL,(Lock_List_Pointer & %FFFF)
	LD	A,L
	OR	A,H
	JP	Z,L1B11 & %FFFF

	JR	L1CDC


L1CC4:	INC	HL
	INC	HL
	LD	A,(Lock_Unlock_F42_F43 & %FFFF)
	AND	A,(HL)
	JP	Z,OpenX06 & %FFFF

	DEC	HL
	DEC	HL
	CALL	L17ED & %FFFF
	JR	Z,L1CDC

	LD	A,(Lock_Unlock_F42_F43 & %FFFF)
	RLA
	JP	C,OpenX06 & %FFFF

L1CDC:	LD	A,(FCB_Exists_Flag & %FFFF)
	OR	A,A
	JR	Z,L1CF6

	CALL	GET$LABEL$FLAG & %FFFF
	AND	A,80h
	JR	Z,L1CF6

	CALL	L1345 & %FFFF
	AND	A,0C0h
	JR	Z,L1CF6

	CALL	L13A9 & %FFFF

L1CF6:	CALL	MakeandOpenNewFile & %FFFF
L1CF9:	CALL	Reset_ChkSum_FCB & %FFFF
L1CFC:	CALL	CHKCNT & %FFFF
	RET	Z

	CALL	GET$LABEL$FLAG & %FFFF
	OR	A
	JR	Z,L1D5E

	CALL	L1345 & %FFFF
	JR	NZ,L1D2B
	CALL	GET$LABEL$FLAG & %FFFF
	AND	A,10h
	JR	Z,L1D5E
	LD	A,0FFh
	LD	(Make_And_Srch_XFCB_Flg & %FFFF),A
	CALL	MakeandOpenNewFile & %FFFF
	JR	NZ,L1D32

	LD	C,0Fh
	CALL	SEARCH & %FFFF
	CALL	L0B1A & %FFFF
	JP	PRESET$STATUS$CODE & %FFFF


L1D2B:	LD	A,(FCB_Exists_Flag & %FFFF)
	OR	A,A
	JR	NZ,L1D5E

L1D32:	CALL	L1382 & %FFFF
L1D35:	CALL	L069C & %FFFF
L1D38:	LD	A,(Attributes & %FFFF)
	AND	A,40h
	JR	Z,L1D5B

	EX	DE,HL
	LD	HL,(ResBDOS_Buffer & %FFFF)
	LD	BC,8
	ADD	HL,BC
	EX	DE,HL
	LD	A,(DE)
	AND	A,0E0h
	JR	NZ,L1D51

	LD	A,80

L1D51:	PUSH	AF
	CALL	L136A & %FFFF
	POP	AF
	LD	(HL),A
	CALL	L130D & %FFFF
	LD	(HL),B

L1D5B:	CALL	L1B8D & %FFFF

L1D5E:	LD	A,(Lock_Unlock_F42_F43 & %FFFF)
L1D61:	LD	(Attributes & %FFFF),A
	AND	A,40h
	RLA
	LD	(FCB_High_Extent_Bits & %FFFF),A
	LD	A,(Directory_Count_Save +1 & %FFFF)
	INC	A
	JR	NZ,L1D7A

	CALL	Set_DirCnt_Eq_Emty_DirCnt & %FFFF
	CALL	GET$DIR$RECORD & %FFFF
	JP	L1B16 & %FFFF

L1D7A:	CALL	L1805 & %FFFF
	JP	L1AFE & %FFFF


L1D80:	JP	L069C & %FFFF


L1D83:	LD	A,8


;	MOVE ERROR CODE TO C REG

ERROR$CODE$TOC:
	LD	C,A


;	DETERMINE HOW TO SHOW ERROR MESSAGE/STATUS AT EXIT

HANDLE$ERROR$MESSAGE:
	LD	(Address_Returned +1 & %FFFF),A
	CALL	PRESET$STATUS$CODE & %FFFF
;	CALL	GET$EXTENDED$ERROR & %FFFF
	BIT		7,(IX +PD_name_4)

	JP	NZ,EXITOUT & %FFFF	;IF EXTENED ERRORS BRANCH

	LD	A,C	;GET ERROR CODE
	SUB	A,3	;KNOCK OFF 3
	LD	L,A	;SET IN L
	LD	H,0	;UPPER INDE IS 0
	ADD	HL,HL	;DOUBLE ENTRY INDEX
	LD	DE,ERROR$MESSAGE$TABLE & %FFFF	;MESSAGE TABLE HERE
	ADD	HL,DE	;GOT MESSAGE POINTER
	LD	E,(HL)	;LOW TO E
	INC	HL	;NEXT
	LD	D,(HL)	;HI TO D
	EX	DE,HL	;DE<>HL
	JP	PRINT$BDOS$ERRORS & %FFFF


;	RENAME FILE

RENAME:	CALL	L1220 & %FFFF
	JP	L0BD0 & %FFFF



GLOGIN:	LD	HL,(DriveLoginVector & %FFFF)
	JR	SAVE$RETURN$CODE



;	RETURN CURRENT DISK

GETDRV:	LD	A,(Current_Selected_Disk & %FFFF)
	JP	SAVE$STATUS & %FFFF



DMASET:	LD	HL,(FCB_Pointer & %FFFF)

InternalSetDMAadr:	EX	DE,HL
;	CALL	RLR##	;GET PDA
;	LD	HL,(ReadyListRoot & %FFFF)
;	LD	BC,14h	;INDEX FOR DMA
;	ADD	HL,BC	;MAKE IT

;	LD	(HL),E	;SET LOW
;	INC	HL	;NEXT
;	LD	(HL),D	;SET HI			;pick up (PD.PD_DMA)

;	EX	DE,HL	;DE<>HL
;	LD	(DMAadrToUse & %FFFF),HL	;SAVE DMA HERE

	LD		HL,(IX +PD_DMA)
	LD		(DMAadrToUse & %FFFF),HL	;*2*

	JP	SETDMA & %FFFF


;	GET ADDRESS OF ALLOCATION VECTOR

GALLOC:	CALL	CHECK$SELECT$ACTIVE & %FFFF
	LD	HL,(CurALVaddress & %FFFF)
	JR	SAVE$RETURN$CODE


;	WRITE PROTECT DISK

MAKRO:	LD	A,0FFh
	LD	(Set_Read_Only_Flag & %FFFF),A
	LD	A,(Current_Selected_Disk & %FFFF)
	LD	B,A
	LD	HL,0001

	OR	A,A
	JR	Z,$F					;don't spin if count=0

SpinHL2:ADD	HL,HL					;SPINBITH
	DJNZ	SpinHL2

$$:	CALL	L186E & %FFFF
	JP	SETRO & %FFFF


;	GET R/O VECTOR

GROVEC:	LD	HL,(Read_Only_Drv_Vec & %FFFF)
	JR	SAVE$RETURN$CODE


;	SET FILE ATTRIBUTES

SETATT:	CALL	Check_Drv_is_RO & %FFFF
	CALL	CHECK$QMARK$INFCB & %FFFF
	CALL	L1220 & %FFFF
	CALL	L1291 & %FFFF
	CALL	L0C21 & %FFFF
	JP	L08FB & %FFFF


;	GET DISK PARAMETER ADDRESS

GETPAR:	CALL	CHECK$SELECT$ACTIVE & %FFFF
	LD	HL,(CurDPBaddress & %FFFF)


;	SAVE RETURN CODE FOR FUNCTION

SAVE$RETURN$CODE:
	LD	(Address_Returned & %FFFF),HL
	RET


;	GET OR SET USER CODE

MODUSR:	LD	A,(Low_Info_Flag & %FFFF)
	CP	A,0FFh
	JR	NZ,SET$USER$IN$PROCESS

	LD	A,(Current_User_Nmbr & %FFFF)
	JP	SAVE$STATUS & %FFFF



SET$USER$IN$PROCESS:
;	AND	0Fh
;	LD	(Current_User_Nmbr & %FFFF),A
;	PUSH	AF	;SAVE IT
;	CALL	RLR##	;GET PD
;	LD	HL,(ReadyListRoot & %FFFF)
;	LD	BC,16h	;DRIVE/USER BYTE INDEX
;	ADD	HL,BC	;GET POINTER
;	POP	BC	;B HAS USER
;	LD	A,(HL)	;GET PD DRIVE/USER
;	AND	0F0h	;KEEP DRIVE
;	OR	B	;SET USER
;	LD	(HL),A	;UPDATE PD


	AND		A,0Fh			;*4*
	LD		(Current_User_Nmbr & %FFFF),A
	LD		B,A			;B HAS USER

	LD		A,0F0h
	AND		A,(IX +PD_Drive_User)

	OR		B			;SET USER
	LD		(IX +PD_Drive_User),A	;UPDATE PD

	RET


;	READ RANDOM RECORD

REDRND:	CALL	PREPARE$FCB$AND$DRIVE & %FFFF
	CALL	Patch6 & %FFFF
	JP	L1119 & %FFFF


;	WRITE RANDOM RECORD

WRTRND:	CALL	PREPARE$FCB$AND$DRIVE & %FFFF
	CALL	Patch6 & %FFFF
	JP	L1122 & %FFFF


;	COMPUTE FILE SIZE

FILSIZ:	CALL	PREPARE$FCB$AND$DRIVE & %FFFF
	CALL	CHECK$QMARK$INFCB & %FFFF
	JP	L115E & %FFFF


;	RESET DRIVE

RESDRV:	CALL	L1861 & %FFFF
L1E4B:	LD	HL,(FCB_Pointer & %FFFF)
	LD	A,L
	CPL
	LD	E,A
	LD	A,H
	CPL
	LD	HL,(DriveLoginVector & %FFFF)
	AND	H
	LD	D,A
	LD	A,L
	AND	A,E
	LD	E,A
	LD	HL,(Read_Only_Drv_Vec & %FFFF)
	EX	DE,HL
	LD	(DriveLoginVector & %FFFF),HL
	PUSH	HL
	CALL	L1845 & %FFFF
	LD	(Read_Only_Drv_Vec & %FFFF),HL
	POP	HL
	EX	DE,HL
	LD	HL,(Removable_Log_In_Disks & %FFFF)
	CALL	L1845 & %FFFF
	LD	(Removable_Log_In_Disks & %FFFF),HL
	LD	HL,(DriveLoginVector & %FFFF)
	LD	A,(Current_Disk & %FFFF)
	CALL	Test_Vector1 & %FFFF
	RET	NZ

	LD	A,0FFh
	LD	(Current_Disk & %FFFF),A
	RET


;	ACCESS DRIVE

ACCDRV:	LD	HL,Packed_D_Count & %FFFF
	LD	A,0FFh
	LD	(HL),A
	INC	HL
	LD	(HL),A
	INC	HL
	LD	(HL),A
	XOR	A,A
	EX	DE,HL
	LD	BC,10h

L1E93:	ADD	HL,HL
	ADC	A,B
	DEC	C
	JR	NZ,L1E93

	OR	A
	RET	Z

	LD	(MultiSector_Count & %FFFF),A
	DEC	A
	PUSH	AF
	CALL	L1EA7 & %FFFF
	POP	AF
	JP	L1B11 & %FFFF



L1EA7:	CALL	L16A8 & %FFFF
	POP	HL
	CALL	L1650 & %FFFF
	POP	BC
	ADD	A,B
	JP	C,L1B1D & %FFFF

	SUB	(HL)
	JP	NC,L1B1D & %FFFF

	LD	HL,(FCB_Pointer & %FFFF)
	LD	A,(Current_Disk & %FFFF)
	PUSH	AF
	LD	A,10h

L1EC0:	DEC	A
	ADD	HL,HL
	JR	C,L1ECE

L1EC5:	OR	A,A
	JR	NZ,L1EC0

	POP	AF
	LD	(Current_Disk & %FFFF),A
	RET


L1ECE:	PUSH	AF
	PUSH	HL
	LD	(Current_Disk & %FFFF),A
	CALL	L163F & %FFFF
	POP	HL
	POP	AF
	JR	L1EC5


;	FREE DRIVE

FREDRV:		LD	HL,(Open_Files_Root & %FFFF)
		LD	A,H
		OR	L
		RET	Z

		XOR	A,A
		LD	(Directory_Location_Flag & %FFFF),A
		INC	A
		LD	(Sequential_IO_Flag & %FFFF),A
		LD	HL,(FCB_Pointer & %FFFF)
		LD	A,H
		CP	A,L
		JR	NZ,$F

		INC	A
		JR	NZ,$F

		LD	(Sequential_IO_Flag & %FFFF),A
		CALL	Free_Files & %FFFF

		JR	Free_Drive3


$$:		LD	A,(Current_Disk & %FFFF)
		PUSH	AF
		LD	A,16

$$:		DEC	A
		ADD	HL,HL
		JR	C,$F

L1F09:		OR	A,A
		JR	NZ,$B

		POP	AF
		LD	(Current_Disk & %FFFF),A


Free_Drive3:	LD	A,(Directory_Location_Flag & %FFFF)
		OR	A,A
		RET	Z

		LD	A,(PD_MultiSector_Count & %FFFF)
	JP	L150A & %FFFF


$$:	PUSH	AF
	PUSH	HL
	LD	(Current_Disk & %FFFF),A
	CALL	Free_Files & %FFFF
	POP	HL
	POP	AF
	JR	L1F09


;	WRITE RANDOM RECORD WITH ZERO FILL

WRITE$RAN$ZERO$FILL:
	CALL	PREPARE$FCB$AND$DRIVE & %FFFF
	CALL	Patch6 & %FFFF
	LD	A,2
	LD	(Sequential_IO_Flag & %FFFF),A
	LD	C,00
	CALL	L1066 & %FFFF
;	CALL	Z,L0F03
;	RET
	JP	Z,L0F03 & %FFFF
	RET


;	LOCK RECORD

LOCK$RECORD:LD	A,0FFh
	LD	(Lock_Unlock_F42_F43 & %FFFF),A
	JP	L16CB & %FFFF


;	UNLOCK RECORD

UNLOCK$RECORD:
	XOR	A,A
	LD	(Lock_Unlock_F42_F43 & %FFFF),A
	JP	L16CB & %FFFF


;	SET MULTI SECTOR COUNT FOR DISK I/O

SET$MULTI$SECTOR$CNT:
	LD	A,E
	OR	A,A
	JP	Z,PRESET$STATUS$CODE & %FFFF

	CP	11h
	JP	NC,PRESET$STATUS$CODE & %FFFF

	LD	(MultiSector_Count & %FFFF),A
	LD	(IX +PD_MultiSec_Count),A	;SET THE SECTOR NUMBER ;*5*
	RET


;	SET BDOS ERROR MODE FOR CALLING PROCESS

SET$ERROR$MODE:
	INC		E
	JR		NZ,$F			;E wasn't = FF

	SET		7,(IX +PD_name_4)
	RES		7,(IX +PD_name_5)	;E was = FF,: set to Return Error to application mode; do not Display and Terminate
	RET


$$:	INC		E
	JR		NZ,$F			;E wasn't = FE

	RES		7,(IX +PD_name_4)
	SET		7,(IX +PD_name_5)	;E was = FE, set to Return Error mode and Display Error
	RET
			

$$:	RES		7,(IX +PD_name_4)
	RES		7,(IX +PD_name_5)	;any other value, set to default mode: Display and Terminate
	RET


;	GET DISK FREE SPACE

GET$DISK$FREE$SPACE:
	CALL	L11A9 & %FFFF
	LD	HL,(CurALVaddress & %FFFF)
	EX	DE,HL
	CALL	GETAL & %FFFF
	LD	BC,0000
L1F8A:	LD	A,(DE)
L1F8B:	OR	A,A
	JR	Z,L1F97

L1F8F:	RRA
	JR	NC,L1F8F

	INC	BC
	JR	L1F8B


L1F97:	INC	DE
	DEC	HL
	LD	A,L
	OR	A,H
	JR	NZ,L1F8A

	LD	HL,(Max_Allocation_Number & %FFFF)
	INC	HL
;	LD	A,L
;	SUB	A,C
;	LD	L,A
;	LD	A,H
;	SBC	A,B
;	LD	H,A
	CP	A,A
	SBC	HL,BC

	LD	A,(Block_Shift_Factor & %FFFF)
;	LD	C,A
	LD	B,A
	XOR	A,A

$$:	ADD	HL,HL			;MULTIPLY HL, SLIDE HL LEFT BY C BYTES
	ADC	A,A			;CARRY TO ACC
	DJNZ	$B			;CALL	SPINBIT

	EX	DE,HL
	LD	HL,(ResBDOS_Buffer & %FFFF)
	LD	(HL),DE

	INC	HL
	INC	HL
	LD	(HL),A
	RET


;	FLUSH DISK BUFFERS

FLUSH:	LD	HL,PERCHK & %FFFF
	PUSH	HL
	LD	BC,0FFFFh
	CALL.IL	SetDMAaddress
	POP	HL
	JP	SETDMA & %FFFF


;	SET DIRECTORY LABEL

SET$DIR$LABEL:
	CALL	L1220 & %FFFF
	CALL	Check_Drv_is_RO & %FFFF
	LD	HL,(FCB_Pointer & %FFFF)
	LD	(HL),20h
	LD	C,1
	CALL	Set_Empty_Dir_Cnt & %FFFF
	CALL	SEARCH & %FFFF
	JR	NZ,L1FED

	LD	A,0FFh
	LD	(Make_And_Srch_XFCB_Flg & %FFFF),A
	CALL	MakeandOpenNewFile & %FFFF
	RET	Z

	CALL	L1382 & %FFFF
	CALL	L13C9 & %FFFF

L1FED:	CALL	L13CF & %FFFF
	CALL	L136A & %FFFF
	CALL	L13A9 & %FFFF
	LD	BC,0000
	CALL	L1388 & %FFFF
	LD	A,(DE)
	OR	A,1
	LD	(HL),A
	PUSH	HL
	LD	HL,(CurDrvLabelByteAdr & %FFFF)
	LD	(HL),A
	POP	HL

L2006:	LD	A,(DE)
	AND	A,1
	JP	Z,GET$AND$WRT$DIRSEC & %FFFF

	LD	DE,8
	CALL	L1378 & %FFFF
	CALL	L130D & %FFFF
	LD	(HL),B
	LD	DE,0FFF8h			;negative number used for subtracting?
	CALL	L1378 & %FFFF
	JP	GET$AND$WRT$DIRSEC & %FFFF


;	RETURN DIRECTORY LABEL

RETURN$DIR$LABEL:
	CALL	L11A9 & %FFFF
	CALL	GET$LABEL$FLAG & %FFFF
	JP	SAVE$STATUS & %FFFF


;	READ EXTENEDED FCB

READ$XFCB:	CALL	L1220 & %FFFF
	CALL	CHECK$QMARK$INFCB & %FFFF
	CALL	L1345 & %FFFF
	LD	A,0FFh
	JP	Z,SAVE$STATUS & %FFFF

	LD	HL,(FCB_Pointer & %FFFF)
;	LD	C,32
;	JP	MOVE & %FFFF

		LD		A,B
		LD		BC,32
		EX		DE,HL
		LDIR
		EX		DE,HL
		LD		B,A			;in case B was of value
		RET


;	WRITE EXTENDED FCB

WRITE$XFCB:	CALL	L1220 & %FFFF
	CALL	CHECK$QMARK$INFCB & %FFFF
	CALL	Set_Empty_Dir_Cnt & %FFFF
	CALL	L1345 & %FFFF
	JR	NZ,L2066

	CALL	GET$LABEL$FLAG & %FFFF
	OR	A,A
	LD	A,0FFh
	JP	Z,SAVE$STATUS & %FFFF

	LD	(Make_And_Srch_XFCB_Flg & %FFFF),A
	LD	C,0Ch
	CALL	SEARCH & %FFFF
	RET	Z

	CALL	MakeandOpenNewFile & %FFFF
	RET	Z

	CALL	L1382 & %FFFF

L2066:	CALL	L13A5 & %FFFF
	PUSH	HL
	CALL	GETEX & %FFFF
	POP	DE
	EX	DE,HL
	LD	A,(HL)
	OR	A,A
	JR	NZ,L207A

	LD	A,(DE)
	AND	A,01
	JP	Z,GET$AND$WRT$DIRSEC & %FFFF

L207A:	LD	A,(DE)
	AND	A,0E0h
	JR	NZ,L2082

	LD	A,80h

L2082:	LD	(HL),A
	JP	L2006 & %FFFF


;	SET SYSTEM DATE AND TIME

SET$DATE$TIME:;	LD	HL,SystemData & %FFFF
;		CALL	MOVE$4$BYTES & %FFFF
;		LD	(HL),00
;		RET
		EX		DE,HL
		LD		DE,SystemData & %FFFF
		LD		BC,5
		LDIR
		RET

;	GET SYSTEM DATE AND TIME

GET$DATE$TIME:;	LD	HL,SystemData & %FFFF
;		EX	DE,HL
		LD		HL,SystemData & %FFFF
		LD		BC,5
		LDIR
		RET

;	MOVE 4 BYTES FROM (DE) TO (HL)

;MOVE$4$BYTES:	LD	C,4
;		JP	MOVE & %FFFF


;	SET DEFAULT PASSWORD ROUTINE

SET$DEFAULT$PASSWORD:
	CALL	L12F4 & %FFFF
	INC	A
	RET	Z

	LD	BC,7
	ADD	HL,BC
	EX	DE,HL
	LD	BC,8
	PUSH	HL
	JP	L1319 & %FFFF


;	RETURN SERIAL NUMBER ROUTINE

RETURN$SER$NUMBER:
		;LD	HL,(SYSTEM$DATA$PAGE & %FFFF)
		;LD	L,0B5h		;INDEX TO SERIAL NUMBER
		;EX	DE,HL
;		LD	DE,SystemData +0B5h & %FFFF
;		LD	C,6
;		JP	MOVE & %FFFF

		LD	HL,SystemData +0B5h & %FFFF
		LD	BC,6
		LDIR
		RET


;	SET ERROR FOR SELECTED FUNCTON

SET$FCN$ERROR:	XOR	A,A
	LD	(Sel_Err_Flag_F27_F31 & %FFFF),A
	LD	HL,0FFFFh
	LD	(Address_Returned & %FFFF),HL


;	EXIT ROUTINE

EXITOUT:LD	A,(File_Reselection_Flag & %FFFF)
	OR	A,A
	JR	Z,NOT$A$FILE$OPERATION

	LD	A,(Compute_FCB_CkSum_Flag & %FFFF)
	OR	A
	CALL	NZ,CHECKSUM$TO$S1$FIELD & %FFFF
	LD	A,(XFCB_ReadOnly_Flag & %FFFF)
	OR	A
	JR	Z,L20E4

	LD	HL,(FCB_Pointer & %FFFF)
	LD	DE,7
	ADD	HL,DE
	OR	(HL)
	LD	(HL),A


L20E4:	CALL	GETEX & %FFFF
	LD	A,(FCB_High_Extent_Bits & %FFFF)
	CP	A,60h	;' (CAN BE 60H OR E0H)
	JR	NZ,L20F5	;SKIP NEXT

	LD	DE,0FFFCh	;INDEX BACK TO NAME 8
	ADD	HL,DE	;MAKE IT
	LD	A,80h	;SET ATTRIB 8


L20F5:	OR	A,(HL)	;WE INCLUDE/EXCLUDE ATTRIB 8
	LD	(HL),A	;NOW
	LD	A,(Dir_Extent_Rec_Count & %FFFF)
	OR	A,A
	JR	Z,L2103

	CALL	Get_Record_Count & %FFFF
	OR	(HL)
	LD	(HL),A

L2103:	LD	HL,(FCB_Pointer & %FFFF)
	LD	(HL),00
	LD	A,(Drv_Specified_In_FCB & %FFFF)
	OR	A,A
	JR	Z,NOT$A$FILE$OPERATION

	LD	(HL),A
	LD	A,(Old_Disk & %FFFF)
	LD	(Current_Selected_Disk & %FFFF),A


NOT$A$FILE$OPERATION:
;	LD	HL,(EntrySP & %FFFF)
;	LD	SP,HL
	LD	SP,(EntrySP & %FFFF)
	LD	HL,(Address_Returned & %FFFF)
	LD	A,L
	LD	B,H
	RET


;	MAIN WORKING STORAGE AREA


EmptyFCB_E5h:		db	0E5h		;DELETED FILE BYTE
Read_Only_Drv_Vec:	dw	0000		;read-only disk vector
DriveLoginVector:	dw	0000		;DRIVE LOG VECTOR
Removable_Log_In_Disks:	dw	0000		;WORKING DRIVE VECTOR
Removable_Test_Vector:	dw	0000		;GENERAL VECTOR
New_tlog_vector:	dw	0000
Removable_Drv_Type:	db	00		;WRITE TYPE 0-3 rem$drv
DMAadrToUse:		dw	0080h		;initial DMA address is 80h ... for transfers
CurDirMaxValue:		ds	2		;DPH SCRATCH 0 = MAX USED DIRECTORY LOCATION
CurTrackAddress:	ds	2		;DPH SCRATCH 1
CurRecordAddress:	ds	2		;DPH SCRATCH 2 = MP/M RECORD FOR EXTENT
CurDrvLabelByteAdr:	ds	2
CurDPBaddress:		ds	2
CurCSVaddress:		ds	2		;CSV
CurALVaddress:		ds	2		;ALV


;	sectpt - offset obtained from disk parm block at dpbaddr (data must be adjacent, do not insert variables)

SectorsPerTrack:	ds	2		;SECTORS PER TRACK
Block_Shift_Factor:	ds	1		;BSH
Block_Mask:		ds	1		;BLM
Extent_Mask:		ds	1		;EXTENT MASK
Max_Allocation_Number:	ds	2		;STORAGE IN BLOCKLS
Max_Num_Dir_Entries:	ds	2		;DIRECTORY ENTRIES
Rsrv_Directory_Blocks:	ds	2		;RESERVED BLOCKS FOR DIRECTORY L2146
Checksum_Vec_Size:	db	2		;CHECKSUM VECTOR LOW
Tracks_Offset_At_Begin:	ds	2		;SYSTEM TRAKS


;	local variables

Sel_Err_Flag_F27_F31:	ds	1		;SEL ERR FLAG FOR FXS 27 & 31
Sec_Translate_Address:	ds	2		;TRANSLATE SECTOR ADDRESS
Lock_Unlock_F42_F43:	ds	1		;LOCK FLAG
Directory_Location_Flag:ds	1		;directory flag in rename, etc.
FCB_Exists_Flag:	db	1		;READ OR WRITE FLAG 2
Sequential_IO_Flag:	ds	1		;DISK CODE BYTE 1 if sequential i/o
Low_Info_Flag:		ds	1		;TESTED drive CODE FLAG low(info)
DMindex_For_Disk_Write:	ds	1		;local for diskwrite
Search_Length:		ds	1		;FCB SEARCH CODE
Search_Address:		ds	2		;FCB USED IN SEARCH OPERATION LO
Dir_Extent_Rec_Count:	ds	1		;HI
Search_XFCB_Flag:	ds	1
OneByte_Alloc_Blk_Flag:	ds	1		;FLAG FOR 1K BLOCKS set true if single byte allocation map
Current_Selected_Disk:	ds	1		;CURRENT DRIVE;CURRENTLY SELECTED DISK
Old_Disk:		ds	1		;LAST DRIVE  disk on entry to BNKBDOS
RecCount_CurrentFCB:	ds	1		;RECORD IN CURRENT BLOCK  record count in current fcb
Extent_Value:		ds	1		;EXTENT RECORD COUNT HI  extent number and extmsk
Open_Reel_Module:	ds	1		;OPEN$REEL MODULE SAVE FIELD
			ds	1		;OPEN$REEL EXTENT SAVE FIELD no longer used; consider deleting later
Current_Virtual_Rec:	ds	1		;EXTENT RECORD COUNT LO;current virtual record
Current_Actual_Rec:	ds	3		;CURRENT DISK RECORD LO  current actual record


;	SHELL FCB SAVE AREA

RandomRecordSave:	dw24	000000
A_Record_1:		ds	2		;DIRECTORY POINTER current actual block# * blkmsk
Attributes:		db	00		;ATTRIBUTE INDEX BYTE, ATTRIBUTE HOLD AREA


;*	 Following variables order critical	*	*	*

MultiSector_Count:	db	1		;multi-sector count
PD_MultiSector_Count:	db	00		;process descriptor multi-sector count limit
FCB_High_Extent_Bits:	db	00		;FCB HIGH EXT BITS
XFCB_ReadOnly_Flag	db	00		;XFCB READ ONLY FLAG
Current_Disk:		db	00		;CURRENT DISK


;	MP/M VARIABLES	*

Packed_D_Count:		dw24	000000		;SAVED CURRENT DISK RECORD
Process_Descriptor_Adr:	dw	0000		;
;*	*	*	*	*	*	*	*	*

Current_Lock_List_Ptr:	dw	0000		;ORIGINAL LOCK LIST BASE
Previous_Lock_List_Ptr:	dw	0000		;LOCK LIST POINTER
Directory_Count_Save:	dw	0000		;SAVED COPY OF DIRECTORY COUNT
Directory_Block_Save:	dw	0000		;SAVED COPY OF DIR. BLOCK
Count_0_Save:		dw	0000
			dw	0000		;sdblk0 -not referenced
Do_Not_Close_File:	db	00
Locked_File_Count:	dw	0000		;MP/M temp variable for opened and/or locked file count
Locked_File_ID:		dw	0000		;MP/M temp variable
Deleted_Files_Flag:	db	00
Lock_Shell:		db	00
Lock_SP:		dw	0000
Set_Read_Only_Flag:	db	00
Check_Disk:		db	00
Flush_Drv_Vec_Flag:	db	00
			db	00		;fcb$cks$valid not referenced

;	local variables for directory access

Directory_Offset_Ptr:	ds	1		;DIRECTORY OFFSET directory pointer 0,1,2,3
Empty_Directory_Count:	ds	2		;SAVED DIRECTORY COUNT	EMPTY DIRECTORY DCNT	XDCNT
Empty_Directory_Block:	ds	2		;SAVED DIR BLOCK	EMPTY DIRECTORY BLOCK
Directory_Counter:	ds	2		;INITIAL DIRECTORY COUNT	directory counter 0,1,...,dirmax
Directory_Block_Index:	ds	2		;INITIAL DIR BLOCK	DIRECTORY BLOCK INDEX
Search_User0_Pass_Flag:	ds	1		;SEARCH USER 0 PASS FLAG (PASS=password?)


;	local variables initialized by bdos at entry

File_Reselection_Flag:	ds	1		;reselection flag
Drv_Specified_In_FCB:	ds	1		;disk named in fcb
Compute_FCB_CkSum_Flag:	ds	1
Srch_User_0_File_Open:	ds	1		;SEARCH USER 0 FOR FILE (OPEN)
Make_And_Srch_XFCB_Flg:	ds	1		;MAKE & SEARCH XFCB FLAG
Find_XFCB_Flag:		ds	1		;SEARCH FIND XFCB FLAG
DefaultPassword:
			blkw	64,0000


;	BNKBDOS patch area

Patch00000:	ADD	HL,BC
	LD	A,(HL)
	AND	A,0Fh
	CP	A,9
	JP	NC,PRESET$STATUS$CODE & %FFFF

	LD	A,(HL)
	ADD	A,A
	ADD	A,A
	ADD	A,A
	LD	H,0
	LD	L,A
	LD	BC,DefaultPassword & %FFFF
	ADD	HL,BC
	RET



Patch0000:	JP	NZ,DM_Set_1 & %FFFF

		CALL	Test_Unlocked & %FFFF
		JP	Z,DM_Set_1 & %FFFF

		JP	DM_Set_05 & %FFFF



Patch000:	CP	A,15
		RET	Z

		CALL	Get_Record_Count & %FFFF
		LD	(HL),128
		RET



Patch0:		PUSH	BC
		CALL	Get_Directory_Extent & %FFFF
		POP	BC
		CP	A,C
		RET	NC 					;dir$ext > ext

		CALL	Test_Unlocked & %FFFF
		RET	NZ

		POP	DE
		EX	(SP),HL
		LD	B,L
		INC	B
		EX	(SP),HL
		PUSH	DE
		RET	NZ 				;write operation

		INC	B
		POP	DE
		POP	DE
		JP	Set_Lock_Return_to_1 & %FFFF 	;reading beyond written extent


;	return PD CP/M file operation compatibility mode attribute in A

Test_CmpMode_Bit:PUSH	HL
		LD	HL,(Process_Descriptor_Adr & %FFFF)
		LD	DE,PD_Compatibility_Bits
		ADD	HL,DE
		LD	A,(HL)
		POP	HL
		RET


Patch1:		CALL	GET$DIR$RECORD & %FFFF
		LD	HL,Attributes & %FFFF
		LD	A,(HL)				;is open mode default?
		RLA
		RET	NC				;no

		CALL	Test_CmpMode_Bit & %FFFF	;is comp att F1 = 1?
		RLA
		RET	NC				;no

		LD	(HL),20h			;set open mode to r/o
		RET


Patch2:		LD	B,A				;is open mode default?
		RLA
		JR	NC,$F				;no

		CALL	Test_CmpMode_Bit & %FFFF	;is comp att F1 = 1
		RLA
		JR	NC,$F				;no

		LD	B,20h				;set open mode to r/o

$$:		LD	A,B
		LD	(Lock_Unlock_F42_F43 & %FFFF),A
		RET


Patch3:		RLA					;is comp att F1 = 1
		LD	A,(HL)
		JR	NC,$F				;no
		RLA
		RLA

$$:		RLA
		JP	NC,OpenX06 & %FFFF		;jump if not default open mode
		RET



Patch4:		LD	(HL),0FFh			;mark lock list item as closed
		PUSH	DE
		CALL	Reset_ChkSum_FCB & %FFFF
		POP	HL
		LD	(Locked_File_ID & %FFFF),HL	;save addr of lock list item
		LD	A,(FCB_High_Extent_Bits & %FFFF);is open mode default?
		OR	A,A
		RET	NZ				;no - delete lock list item

		LD	A,(Attributes & %FFFF)		;has extended lock been requested?
		RLA
		RLA
		RET	NC				;no - delete lock list item

		POP	HL				;dont delete item
		JP	Close_03 & %FFFF


Patch5:		LD	B,A
		CALL	Test_CmpMode_Bit & %FFFF	;does comp att F3 = 1?
		AND	A,20h
		LD	A,B
		JP	Z,ERROR$CODE$TOC & %FFFF	;no - report close checksum error
		JP	Close_000 & %FFFF


Patch6:		CALL	Test_CmpMode_Bit & %FFFF	;if comp att F4 = 1 then dont check FCB checksum
		AND	A,10h
		JP	Z,FCB$CHECKSUMING & %FFFF
		RET


Patch8:		LD	(Current_Disk & %FFFF),A	;push shiftr(tlog,curdsk) on stack
		LD	HL,(Removable_Test_Vector & %FFFF)
		CALL	Test_Vector1 & %FFFF
		POP	HL
		PUSH	AF
		LD	A,(Current_Disk & %FFFF)
		JP	(HL)


Patch9:		POP	HL				;checkdisk includes tlog
		POP	DE
		OR	A,D
		LD	(Check_Disk & %FFFF),A
		JP	(HL)


LOCKCHK1:	LD	B,1
		CALL	Srch_Open_List & %FFFF

		JP	Z,HOME$ON$LOCK1 & %FFFF		;[test$dir]
		RET


Patch11:	CALL	SECGRP & %FFFF			;[index] has block been allocated for this record?
		CALL	TSTGRP & %FFFF			;[allocated]

		LD	HL,1
		RET	Z				;no

		POP	HL				;yes - pop return address
		JP	COMSEC & %FFFF			;return to get$lock$add caller



Patch12:	DEC	A
		LD	(Do_Not_Close_File & %FFFF),A
		CALL	Test_Disk_FCB & %FFFF

		LD	HL,1
		RET


Patch13:		LD	B,3
		CALL	Srch_N_List & %FFFF		; is file opened by another process?
		JP	Z,OpenX06 & %FFFF		; yes - error

		LD	B,3
		CALL	Srch_Open_List & %FFFF

		EX	DE,HL				;DE = address of lock list item
		POP	HL
		EX	(SP),HL				;HL = address of open cnt field in lock list item
		RET


Patch14:	POP	BC				;pop return address
		INC	HL				;advance HL to opencnt high byte
		LD	A,(Attributes & %FFFF)
		AND	A,(HL)
		RET	M				;return if F5' = 1 and opencnt+1 = FF

		INC	(HL)				;is file lock an extended lock?
		EX	DE,HL
		JP	Z,Delete_Item & %FFFF		;yes - delete lock item but dont advance PDCNT for process

		PUSH	BC
		JP	Delete_Item & %FFFF		;delete and advance PDCNT


Patch15:	CALL	Check_Drv_is_RO & %FFFF		;check for r/o disk

Patch16:	CALL	Get_FCB_Attributes & %FFFF	;get interface atts f5' - F8'

		LD	(Attributes & %FFFF),A
		RET


;	MORE WORK AREA

ResBDOS_Buffer:		dw		CommonDma	;working buffer in resbdos

Lock_List_Pointer:	dw		LockListBase
Open_Files_Root:	dw		0000
Locked_Files_Root:	dw		0000
MAX$LOCKED$RECORDS:	db		MaxLockedRecords
MAX$FILES$PER$PROC:	db		MaxOpenFiles


	public		LockListBase

LockListBase:		ds		600h
