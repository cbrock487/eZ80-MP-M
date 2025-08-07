		title	XmodemRCV

;*	*	*	*	*	*	*	*	*	*	*
; XR - Xmodem Receive for Z80 CP/M 2.2 using CON:
; Copyright 2017 Mats Engstrom, SmallRoomLabs
;
; Licensed under the MIT license
;
;	adapted 6 Dec 2024 by Chris Brock as an MP/M II process to enable initial
;	application downloads
;
;
;
;*	*	*	*	*	*	*	*	*	*	*

	include		"OSequates.inc"

;	Common entry points and locations

DeviceNum:	equ		5	;use the sixth SIO port for the modem	

;
; Xbdos function codes
;
;WBOOT:	 EQU	0	; System Reset
;GETCON: EQU	1	; Console Input A<char
;OUTCON: EQU	2	; Console Output E=char
;GETRDR: EQU	3	; Reader Input A<char
;DIRCIO: EQU	6	; Direct Console I/O E=char/FE/FF A<char
PrintString 		equ	9	; Print $ String DE=addr
ReadConsoleBuffer	equ	10	; Read Console Buffer DE=addr
;GETCSTS:EQU	11	; Get Console Status A<status (00empty FFdata)
;GETVER: EQU	12	; Return Version Number HL<version
;RSTDSK: EQU	13	; Reset Disk System
;SETDSK: EQU	14	; Select Disk E=diskno
OpenFile		equ	15	; Open File DE=FCBaddr A<handle (FFerr)
CloseFile		equ	16	; Close File DE=FCBaddr A<handle (FFerr)
SearchForFirst		equ	17	; Search for First DE=FCBaddr A<handle (FFerr)
SearchForNext		equ	18	; Search for Next A<handle (FFerr)
DeleteFile		equ	19	; Delete File DE=FCBaddr A<handle (FFerr)
ReadSequential		equ	20	; Read Sequential DE=FCBaddr A<status (00ok)
WriteSequential  	equ	21	; Write Sequential DE=FCBaddr A<status (00ok)
CreateFile: 		equ	22	; Make File  DE=FCBaddr A<handle (FFerr)
SetDMAadr:		equ	26	; Set DMA Address DE=addr
FlushBuffers		equ	48
XdosDelay		equ	141
TerminateProcess	equ	143
AttConsoleFunc		equ	146
ParseFilename		equ	152
GetDateTime		equ	155
GetProcDescAdr		equ	156
CondAttachList		equ	161
CondAttachConsole	equ	162

; ASCII codes

LF			equ	'J'-40h	; ^J LF
CR 			equ 	'M'-40h	; ^M CR/ENTER
SOH			equ	'A'-40h	; ^A CTRL-A
EOT			equ	'D'-40h	; ^D = End of Transmission
ACK			equ	'F'-40h	; ^F = Positive Acknowledgement
NAK			equ	'U'-40h	; ^U = Negative Acknowledgement
CAN			equ	'X'-40h	; ^X = Cancel
DFCBcr			equ 	DFCB +32 ; Current record


	public		XmodemRcv_Pd
	external	Xdos.ADL,SelectDisk,SetDMAaddress,WriteDisk,UserMemSeg


	section		Common_Bank

;	Process Descriptors must reside in Z80 common bank until I can code an ADL version of relevant XDOS code

XmodemRcv_Pd:		dw		0000
			db		00				;status
			db		250				;priority
			dw		XmdmRcv_SPStop
			db		'XmodemRx'			;process name
			db		04				;list/console
			db		00				;MemSeg
			ds		2				;DPARAM
			ds		2				;THREAD
			dw		scratch & %FFFF	 		;DMA address
			db		00				;disk select
			ds		2				;DCNT
			ds		1				;SEARCHL
			ds		2				;SEARCHa
			ds		2				;PD extent
			ds		4 * 3				;registers AF BC DE		
			dw24		XmodemRcv_Pd			;at birth, IX points to this PD
			ds		3				;at birth, IY points to
			ds		2				;not currently used
			ds		2				;PD extension
			dw24		XmdmRcv_SPLtop			;SPL
			ds		4 * 3				;AF' BC' DE' HL'


	section		System_Bank					;all code and variables can go in System Bank

			ds		32				;40 16 bit words deep
XmdmRcv_SPStop:		dw		XmodemRcv_Entry

			ds		80				;20 levels deep ... 24 bit addresses + MADL byte
XmdmRcv_SPLtop:
			db		03				;at process life creation, 02 for Z80 mode, 03 for ADL mode
			dw24		XmodemRcv_Entry			;SPL and Entry address: use dw for Z80 mode




	.ASSUME		ADL = 1			;ADL 24-bit address mode

;	Process birth starts here. Both stack pointers are already set, as well IX points to base of its Process Descriptor

XmodemRcv_Entry: LD		E,00
		LD		C,110			;set String Delimeter
		CALL.IL		Xdos.ADL

		LD		C,162
		CALL.IL		Xdos.ADL		;do a conditional attach console function

		LD		DE,180
		LD		C,XdosDelay
		CALL.IL		Xdos.ADL		;delay for 3 seconds


;	Print a greeting to the screen

		CALL		InlinePrint		;.IL suffix intentially not used here
		db		'Directory Erase and XMODEM Receive Utility',CR,LF,LF,00


;	ask if to do directory erase

EraseQuestionLoop: CALL		InlinePrint		;.IL suffix intentially not used here
		db		'Proceed with erasing directory?',CR,LF,LF,'	Y or N:',00

		LD		C,3
		CALL.IL		Xdos.ADL

		RES		5,A			;force uppercase

		CP		A,'Y'
		JR		Z,ProceedWithErase

		CP		A,'N'
		JP		Z,XmodemQuestion

		JR		EraseQuestionLoop



;	Ask which drive directory to erase

ProceedWithErase:

$$:		CALL		InlinePrint		;.IL suffix intentially not used here
		db		'Which Drive directory to erase? choose from A through P:',CR,LF,LF,00

		LD		C,3
		CALL.IL		Xdos.ADL

		RES		5,A			;force uppercase

		CP		A,'A'
		JR		C,ProceedWithErase	;unacceptable answer

		CP		A,'Q'
		JR		NC,ProceedWithErase	;unacceptable answer


;	Confirm Drive choice

		LD		(SavedDriveChoice),A

		CALL		InlinePrint
		db		'Please Confirm Drive directory that will be erased is Drive ',00

		LD		A,(SavedDriveChoice)
		LD		E,A
		LD		C,4
		CALL.IL		Xdos.ADL

$$:		CALL		InlinePrint
		db		CR,LF,LF,'	Y or N:',00

		LD		C,3
		CALL.IL		Xdos.ADL

		RES		5,A			;force uppercase

		CP		A,'Y'
		JR		Z,StartErase

		CP		A,'N'
		JP		Z,ProceedWithErase	;re-ask the whichDrive question
		JR		$B			;answer not acceptable, try again

SavedDriveChoice: DB		0FFh


;	at this point Drive directory to erase has been confirmed, begin execution	XIOS is used directly

StartErase	LD		BC,EraseImage
		CALL.IL		SetDMAaddress

		LD		A,(SavedDriveChoice)
		SUB		A,'A'

		LD		C,A		;0=A
		CALL.IL		SelectDisk


		LD.SIS		A,(UserMemSeg & %FFFF)		;returns with the user bank in A -a copy of PD MemSeg (Bank#)
		LD		IYL,A				;save it in A

		LD		A,00
		LD.SIS		(UserMemSeg & %FFFF),A		;returns with the user bank in A -a copy of PD MemSeg (Bank#)
		PUSH		IY


		LD		HL,1024		;record counter 4096 directory entries / 4 entries per record = 1024 128 bytes records to write
		LD		DE,0000

$$:		PUSH		IX
		PUSH		HL
		PUSH		DE

		LD		C,1		;write type 1= DIR
		LD		B,00		;high byte of requested 18 byte record

		CALL.IL		WriteDisk

		CP		A,A
		JR		NZ,$

		POP		DE
		POP		HL
		POP		IX

		INC		DE			;increase the 128 byte record count by 1

		DEC		HL			;decrement the 128 byte record counter
		LD		A,L
		OR		A,H			;check record counter reaching 0000 
		JR		NZ,$B			;still more to do, loop back again


		POP		IY
		LD		A,IYL
		LD.SIS		(UserMemSeg & %FFFF),A	;put the value back as we found it



;	state drive directory erasure completed and ask if to do another

$$:		CALL		InlinePrint
		db		CR,LF,LF,'Directory sucessfully cleared ! ',CR,LF,LF,'Do another directory? Y or N    ',00

		LD		C,3
		CALL.IL		Xdos.ADL

		RES		5,A			;force uppercase

		CP		A,'Y'
		JP		Z,ProceedWithErase

		CP		A,'N'
		JP		Z,XmodemQuestion

		JR		$B



XmodemQuestion:	CALL		InlinePrint		;.IL suffix intentially not used here
		db		'Proceed with receiving an Xmodem file?',CR,LF,LF,'	 Y or N:  ',00

		LD		C,3
		CALL.IL		Xdos.ADL

		RES		5,A				;force uppercase

		CP		A,'Y'
		JR		Z,ProceedWithTransfer

		CP		A,'N'
		JP		Z,Exitt

		JP		EraseQuestionLoop



ProceedWithTransfer:
		CALL		InlinePrint
		db		CR,LF,LF,'Enter name of file to be received: ',00


		LD		HL,ConsoleBuffer +2
		LD		(HL),CR
		LD		DE,ConsoleBuffer +3
		LD		BC,14
		LDIR					;fill read buffer with a delimiter
		

		LD		DE,ConsoleBuffer
		LD		C,ReadConsoleBuffer	;Read Console Buffer function
		CALL.IL		Xdos.ADL


		CALL		InlinePrint
		db		CR,LF,LF,00

		LD		DE,PFCB
		LD		C,152			;Parse Filename function
		CALL.IL		Xdos.ADL

		INC		HL
		LD		A,L
		OR		A,H
		JR		NZ,CheckFileName

		CALL		InlinePrint
		db		CR,LF,LF,'error returned from Parse Filename function',CR,LF,LF,00

		LD		DE,90
		LD		C,XdosDelay
		CALL.IL		Xdos.ADL		;delay for 3 seconds so that the greeting finishes

		JP		ProceedWithTransfer



CheckFileName:	ld		A,(DFCB+1)		; Check if we got a filename
		cp		A,' '
		jp		Z,NoFileName

		CALL		InlinePrint
		db		'Good filename entered.',CR,LF,LF,00

		CALL		InlinePrint		;.IL suffix intentially not used here
		db		'Is this filename correct?   ',00

		CALL.IL		PrintFilename

		CALL		InlinePrint
		db		CR,LF,LF,'		(Y or N)  ',00

		LD		C,3
		CALL.IL		Xdos.ADL

		RES		5,A

		CP		A,'Y'
		JR		Z,$F

		CP		A,'N'
		JP		Z,ProceedWithTransfer
$$:
		CALL.IL		DeleteTheFile

		ld  		DE,DFCB			;Then create new file
		ld 		A,0			; Start at block 0
		ld		(DFCBcr),A
		ld 		C,CreateFile
		CALL.IL		Xdos.ADL		; Returns A in 255 if error opening

		inc 		A
		jp		Z,FailCreateFile

		ld 		A,1			; The first packet is number 1
		ld 		(pktNo),A
		ld 		A,255-1			; Also store the 1-complement of it
		ld 		(pktNo1c),A

GetNewPacket:
		ld		A,20			; We retry 20 times before giving up
		ld 		(retrycnt),A

NPloop:		ld 		A,5			; 5 Seconds of timeout before each new block
		call.IL		GetCharTmo

		jr 		NC,NotPacketTimeout

		ld		HL,retrycnt		; Reached max number of retries?
		dec 		(HL)
		jp 		NZ,$F

		CALL		InlinePrint		; Yes, print message and Exit
		db		CR,LF,'Transmssion failed due to NPloop timeout',CR,LF,LF,00
		JP		Exitt

$$:		ld 		C,NAK			; Send a NAK to the uploader
		call.IL		SendCharToModem		;CONOUT

		jr 		NPloop



NotPacketTimeout:
		cp		A,EOT			; Did uploader say we're finished?
		jp		Z,Done			; Yes, then we're done

		cp 		A,CAN			; Uploader wants to abort transfer?
		jp 		NZ,NotCancelled		; Yes, then we're also done

		CALL		InlinePrint
		db		CR,LF,'Transmission cancelled',CR,LF,LF,00
		JP		ProceedWithTransfer




NotCancelled:	cp		A,SOH			; Did we get a start-of-new-packet?
		jp		NZ,NPloop		; No, go back and try again

		ld		HL,packet		; Save the received char into the...
		ld		(HL),A			; ...packet buffer and...
		inc 		HL			; ...point to the next location
;	push 	HL

		ld 		B,131			; Get 131 more characters for a full packet

GetRestOfPacket: PUSH		HL
		push 		BC
		ld 		A,5			;1
		call.IL		GetCharTmo

		pop 		BC
		pop		HL			; Save the received char into the...
		ld		(HL),A			; ...packet buffer and...
		inc 		HL			; ...point to the next location
	;push 	HL

		djnz		GetRestOfPacket

		ld		HL,packet +3		; Calculate checksum from 128 bytes of data
		ld		B,128
		ld		A,00

csloop:		add		A,(HL)			; Just add up the bytes
		inc		HL
		djnz		csloop

		xor		A,(HL)			; HL points to the received checksum so
		jp		Z,$F			; by XORing it to our sum we check for equality

		CALL		InlinePrint
		db		CR,LF,'Transmssion failed due to CSloop ... checksum does not match',CR,LF,LF,00
		JP		Die

$$:		ld		A,(pktNo)		; Check if agreement of packet numbers
		ld		C,A
		ld		A,(packet +1)
		cp		A,C
		jp		Z,$F

		CALL		InlinePrint
		db		CR,LF,'Transmssion failed due to packet numbers do not agree',CR,LF,LF,00
		JP		Die




$$:		ld		A,(pktNo1c)		; Check if agreement of 1-compl packet numbers
		ld		C,A
		ld		A,(packet +2)
		cp		C
		jp		Z,$F

		CALL		InlinePrint
		db		CR,LF,'Transmssion failed due to 1s complement packet numbers do not match',CR,LF,LF,00
		JP		ProceedWithTransfer


$$:		ld		DE,packet +3		; Reset DMA address to the packet data buff
		ld 		C,SetDMAadr
		CALL.IL		Xdos.ADL


		ld  		DE,DFCB			; File Description Block
		ld 		C,WriteSequential
		CALL.IL		Xdos.ADL


		cp		A,00			; Returns A=0 if ok
		jp		Z,$F

		CALL		InlinePrint
		db		CR,LF,'Failed writing to disk',CR,LF,LF,00
		JP		Die



$$:		ld		HL,pktNo		; Update the packet counters
		inc 		(HL)
		ld		HL,pktNo1c
		dec		(HL)

		ld 		C,ACK			; Tell uploader that we're happy with with
		call.IL		SendCharToModem		; packet and go back and fetch some more

		jp		GetNewPacket
Cancelled:	;?

DeleteTheFile:	ld  		DE,DFCB			; Delete file first
		ld 		C,DeleteFile
		CALL.IL		Xdos.ADL		; Returns A=255 if error, but we don't care

		RET.L

CloseTheFile:	ld  		DE,DFCB			; Close the file
		ld 		C,CloseFile
		CALL.IL		Xdos.ADL

		RET.L


Done:
		call.IL		CloseTheFile
		ld		C,ACK			; Tell uploader we're done
		call.IL		SendCharToModem


;	Print success message and filename

;		ld 		HL,msgSucces1
GoodFilename:	CALL		InlinePrint
		db		CR,LF,'File ',0

		call.IL		PrintFilename


		CALL		InlinePrint
		db		' received successfully',CR,LF,LF,LF,00

		JP		ProceedWithTransfer

;		jr		Exitt

FailCreateFile:	;ld		HL,msgFailCre
		CALL		InlinePrint
		db		'Failed creating file named ',00

		call.IL		PrintFilename

		ld		HL,msgCRLF
		call.IL 	PrintString0
		jr		Exitt


NoFileName:	ld 		HL,msgNoFile
		call 		PrintString0
		JP		ProceedWithTransfer

;		jr		Exitt


Die:
		call.IL 	PrintString0		; Prints message and Exitts from program

		LD		C,FlushBuffers
		CALL.IL		Xdos.ADL

		call.IL		CloseTheFile

		call.IL		DeleteTheFile

Exitt:		LD		DE,%FFFF		;do not release memory segement, and terminate this process unconditionally
		LD		C,TerminateProcess
		CALL.IL		Xdos.ADL		;delay for a very long time instead of freezing the CPU

		DI					;should never arrive here, bujust in case ...
		JR		$


;
; Waits for up to A seconds for a character to become available and
; returns it in A without echo and Carry clear. If timeout then Carry
; it set.

DelayCounter:	DS	2


GetCharTmo:	LD		HL,DelayCounter

		LD		B,A
		LD		C,6
		MLT		BC			;calculate the number of Ticks per second
		LD		(HL),C			;initialize the counter

		CALL.IL		GetModemInStatus	;check if a character has arrived
		JR		NZ,GotOne		;a character has arrived

$$:		LD		DE,10
		LD		C,XdosDelay
		CALL.IL		Xdos.ADL

		CALL.IL		GetModemInStatus	;check if a character has arrived
		JR		NZ,GotOne		;a character has arrived

		LD		HL,DelayCounter

		DEC		(HL)
		JR		NZ,$B


;	fall through when all ticks have been exhausted

		SCF
		RET.L


GotOne:
		CALL.IL		GetCharFromModem

		OR		A,A
		RET.L


;
; Print message pointed top HL until 0
;
PrintString0:
		LD		E,L
		LD		D,H

		LD		C,9				;use the BDOS Print String function
		CALL.IL		Xdos.ADL

		RET.L


;	Prints the 'B' bytes long string pointed to by HL, but no spaces

PrintNoSpaceB:	PUSH		HL
		push		BC

		ld		A,(HL)				; Get character pointed to by HL
		LD		E,A
		LD		C,4
		cp		A,' '				; Don't print spaces

		CALL.IL		NZ,Xdos.ADL

		pop		BC
		POP		HL

		inc		HL				; Advance to next character
		djnz		PrintNoSpaceB			; Loop until B=0

		ret.L



PrintFilename:	ld		A,(DFCB)		; Print the drive
		or		A,A			; If Default drive,then...
		jr		Z,PFnoDrive		; ...don't print the drive name

		add		A,'@'			; The drives are numbered 1-16...
		LD		E,A
		LD		C,4
		CALL.IL		Xdos.ADL

		LD		E,':'
		LD		C,4
		CALL.IL		Xdos.ADL

PFnoDrive:	ld		HL,DFCB+1 		; Start of filename in File Control Block
		ld		B,8			; First part is 8 characters
		call.IL		PrintNoSpaceB 

		LD		E,'.'			; Print the dot between filname & extension
		LD		C,4
		CALL.IL		Xdos.ADL

		ld 		B,3			; Then print the extension
		ld		HL,DFCB+9
		call.IL		PrintNoSpaceB

		ret.L



;	enter: DE -> base of text
;
InlinePrint:	POP		DE
		PUSH		DE
		LD		C,PrintString
		CALL.IL		Xdos.ADL

		POP		HL			;get back base address of text string
		LD		A,00			;end of text tring marker
		LD		BC,80			;search for up to 80 characters
		CPIR					;search for marker and HL will point to return address

		JP		(HL)




; BIOS jump table vectors to be patched
;
;CONST:	jp 	0ff06h	; A=0 if no character is ready, 0FFh if one is
;CONIN:	jp	0ff09h	; Wait until character ready available and return in A
;CONOUT:	jp	0ff0ch	; Write the character in C to the screen




	external		ConsoleStatusADL, ConsoleInputADL, ConOutStatusADL, ConsoleOutputADL

;	Handles in/out ports for data and status


GetModemInStatus:
		LD		D,DeviceNum
		CALL.IL		ConsoleStatusADL	;0E012h

		RET.L


GetModemOutStatus:
		LD		D,DeviceNum
		CALL.IL		ConOutStatusADL		;0E018h

		POP		BC
		POP		DE
		POP		HL
		RET.L


SendCharToModem:
		LD		D,DeviceNum
		CALL.IL		ConsoleOutputADL	;0E01Bh		;out modem data port

		RET.L


GetCharFromModem:
		LD		D,DeviceNum
		CALL.IL		ConsoleInputADL		;0E015h	in modem data port

		RET.L


;	Message strings

msgNoFile: 	DB		'Filename expected',CR,LF,0
msgCRLF:   	DB		CR,LF,0


;	Variables

retrycnt:	DS 		1	; Counter for retries before giving up
chksum:	 	DS		1	; For claculating the ckecksum of the packet
pktNo:	 	DS 		1 	; Current packet Number
pktNo1c: 	DS 		1 	; Current packet Number 1-complemented
packet:	 	DS 		1	; SOH
		DS		1	; PacketN
		DS		1	; -PacketNo,
		DS		128	; data*128,
		DS		1 	; chksum


PFCB:		dw		ConsoleBuffer +2 & %FFFF
		dw		DFCB & %FFFF



ConsoleBuffer:	db		15,00
		ds		15
		ds		110

DFCB:		db		0		;drive 
		db		'           '
		blkb		30,00






scratch:	ds	300

dbuf:		DS 	512


EraseImage:	blkb	128,%E5



	END
