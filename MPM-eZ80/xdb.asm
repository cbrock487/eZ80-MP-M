;		subttl	MP/M II  hard disk  blocking / deblocking module
	nolist
	include		OSequates.inc
	list

	.comment	"

26 Feb 2025 update:
This is the first version in which Compact Flash is addressed with I/O instructions using CPU CS3.

	"







UndfrWrTimeout		equ		6		;41.6 seconds (duration of WatchDog loop) X 10 = over 4 seconds. ...flush write buffer timeout

;	index equates for use in XDB and XIOSDRV as the local DPB's

XDVsize			equ		WrBufTimer +1

CurrentReadSector	equ		3				;the first three bytes of the XDV contain the address of the DPH
CurrentWriteSector	equ		6

ReadBufferBaseAdr	equ		9
WriteBufferBaseAdr	equ		12

DriveOffset		equ		15

WrBufActive		equ		18
WrBufTimer		equ		19


	external	XDVa,Xdos.ADL
	public		SectorTranslate,HomeDisk,SetTrack,SetSector,ResetCompactFlash


;	reset Compact Flash mass storage device one time at power-on initialization -CALLed once from XIOS.ASM

	segment		System_Bank
	.assume		ADL = 1

	.comment	"

ResetCompactFlash:	LD		A,%13
			LD		(CFoutput0),A			;start with CF0 and CF1 Chip Enables both inactive

			LD		B,32
			DJNZ		$				;delay

			LD		A,%9B				;activate reset on both CF0 and CF1 whilekeeping their respective CEs de-selected
			LD		(CFoutput0),A			;activate Reset while keeping CE1 inactive

			LD		B,32
			DJNZ		$

			LD		A,%13				;de-activate both Resets
			LD		(CFoutput0),A

			LD		B,32
			DJNZ		$

			LD		A,%02;12			;keep Resets de-activated & enable CE1 on CF0
			LD		(CFoutput0),A
			RET.L
	"

ResetCompactFlash:	LD		BC,CFoutput0 

$$:			LD		A,%02	;13
			OUT		(BC),A				;start with CF0 and CF1 Chip Enables both inactive
	ret.L
			LD		A,32
$$:			DEC		A
			JR		NZ,$B				;delay

			LD		A,%9B				;activate reset on both CF0 and CF1 whilekeeping their respective CEs de-selected
			OUT		(BC),A				;activate Reset while keeping CE1 inactive

			LD		A,32
$$:			DEC		A
			JR		NZ,$B				;delay

			LD		A,%13				;de-activate both Resets
			OUT		(BC),A

			LD		A,32
$$:			DEC		A
			JR		NZ,$B				;delay

			LD		A,%02				;keep Resets de-activated & enable CE1 on CF0
			OUT		(BC),A

			RET.L


;	enter:		BC = sector number, DE = translation table address or 0000 for do not translate
;	return:		HL = new sector number
		

SectorTranslate:	LD		H,B				;assume no sector translation required
			LD		L,C

HomeDisk:
SetTrack:								;set logical track address	-only used for floppies which is not supported here
SetSector:								;set logical sector number
			RET.L



;	Even though these routines are CALLed by Z80-mode BNKBDOS, these routines are in ADL-mode.
;	Enter:	C = drive

	public	SelectDisk


SelectDisk:	;	LD		A,C
		;	LD		(CurrentDrive),A		;in case WatchDog needs it

			LD		B,XDVsize
			MLT		BC

			LD		HL,XDVa				;base address of all XDVs
			ADD		HL,BC
			LD		(CurrentXDV),HL			;IX base address for later

			LD		HL,(HL)				;pickup the DPH in DE in preparation for exit
			RET.L						;since all 26 drives are implemented, there is no possibility of needing to exit with invalid drive HL=0000


	public		SetDMAaddress

SetDMAaddress:		LD		A,B
			AND		A,C
			INC		A
			JP		Z,FlushDrive

			LD		(atDMAaddress),BC		;Upper byte is undefined for now, but stored
			RET.L


	public		ReadDisk

ReadDisk:
			CALL.IL		RWinit				;find the destination bank, physical sectors and 128 byte record index


;	RWinit has just provided DE = ReqPhysSect and IX -> XDV for the selected drive


;	first, check to see if ReqPhysSect is the same as what's in RdBuffer

			LD		HL,(IX +CurrentReadSector)
			CP		A,A
			SBC		HL,DE

			JR		Z,RdRecFromRdBuf		;it's in the read buffer, get it directly from there


;	it isn't. next, check to see if ReqPhysSect is the same as what's in WrBuffer

			LD		HL,(IX +CurrentWriteSector)
			CP		A
			SBC		HL,DE

			LD		HL,(IX +WriteBufferBaseAdr)
			JR		Z,ReadRecord			;it's in the write buffer, get it directly from there


;	it is in neither in RdBuffer or WrBuffer, so do a physical read into RdBuffer


			LD		HL,(IX +ReadBufferBaseAdr)	;change to RdBuffer

			CALL.IL		CFread				;fill up RdBuffer since it is in neither buffer

			RET.L		NZ				;if there were any errors, go back to BDOS now


;	The proper sector is in RdBuffer, so now name the buffer and recall the RdBuffer address

			LD		HL,(ReqPhysSect)

			LD		(IX +CurrentReadSector),HL	;name RdBuffer

RdRecFromRdBuf:		LD		HL, (IX +ReadBufferBaseAdr)


;	deliver the logical 128 byte record to the user bank at the address contained in atDMA

;	Enter: with source buffer address in HL, a logical record can be delivered from RdBuffer or WrBuffer



;	First, compute which 128 byte logical record address within the buffer


ReadRecord:		LD		DE,(LogicalRecordOffset)
			ADD		HL,DE				;HL -> address inside the read buffer

			LD		DE,(atDMAaddress)		;DE -> User App address to receive the 128 byte record
			LD		BC,128				;byte count


;	Next, check whether the delivery address is in Common Bank or is below CommonBank

			LD		A,D
			CP		CommonBankHighByte
			JR		NC,$F				;it's in Common, transfer method is slightly different

			LDIR						;move a 128 byte record

			SUB		A				;tell BDOS that no errors occurred (if exiting to BDOS)
			RET.L


$$:			LD		B,C				;move the byte count into B since we're switching to DJNZ

$$:			LD		A,(HL)
			LD.S		(DE),A				;guaranteed to always be pointing to Common
			INC		HL
			INC.S		DE
	
			DJNZ		$B


			SUB		A				;tell BDOS that no errors occurred (if exiting to BDOS)
			RET.L




;	0 = deffered write				1 = directory write
;	2 = write to first record of unallocated block	3 = floppy write


;		XIOS write entry point		-uses the absolute record number provided in 24-bit DE

	public		WriteDisk

WriteDisk:
			CALL.IL		RWinit				;find the destination bank and physical sector number

			LD		A,C
			LD		(WriteType),A			;save in case needed by WriteDeferred

			DEC		C
			CALL.IL		Z,SetBufTimer			;condition 1 DIR update

			DEC		C
			JP		Z,Write1stUnAllo		;condition 2

			DEC		C
			CALL.IL		Z,SetBufTimer			;condition 3 -this floppy is (non DIR) write is hot

			JR		Z,Write1stUnAllo

;	Condition 0  -deferred record write

;	first, see if ReqPhysSect matches with WrBuffer

WriteDeferred:		LD		HL,(IX +CurrentWriteSector)
			CP		A
			SBC		HL,DE
			JR		Z,GetRecord			;buffer matches, no need to pre-read

			CALL.IL		FlushBuffer			;buffer doesn't match, flush buffer if necessary

			RET.L		NZ

			LD		A,(WriteType)
			CP		3
			CALL.IL		Z,SetBufTimer

			CP		1
			CALL.IL		Z,SetBufTimer			;make sure TimeOut flag is turned back on after the flush

			LD		HL,(IX +CurrentReadSector)
			CP		A
			SBC		HL,DE
			JR		NZ,PreRead			;no match, it is in neither buffer, so preread into WrBuffer


;	ReqPhysSect matches with RdBuffer, but ReqPhysSect is a write sector, so swap buffers

			LD		HL,(IX +ReadBufferBaseAdr)
			LD		BC,(IX +WriteBufferBaseAdr)

			LD		(IX +ReadBufferBaseAdr),BC
			LD		(IX +WriteBufferBaseAdr),HL


;	since we swappped buffers, mark the read buffer with sector that used to be
;	the write buffer which has already been checked for flushing

			LD		HL,(IX +CurrentWriteSector)

			LD		(IX +CurrentReadSector),HL

			JR		NameWrBuffer			;done -we just "preread" from RdBuffer


;	pre-read is apparently necessary 

PreRead:		LD		HL,(IX +WriteBufferBaseAdr)

			CALL.IL		CFread
			RET.L		NZ				;failed  ... return to sender with error code

			LD		DE,(ReqPhysSect)

NameWrBuffer:		LD		(IX +CurrentWriteSector),DE	;name or rename the write buffer



;	get a logical record from the user's DMA address and transfer it to the write buffer

;	Enter:	nothing required -WriteBuffer has been prepared


GetRecord:		LD		(IX +WrBufActive),True

			LD		HL,(IX +WriteBufferBaseAdr)
			LD		DE,(LogicalRecordOffset)
			ADD		HL,DE
			EX		DE,HL				;DE-> address inside Write Buffer to transfer the 128byte record to

			LD		HL,(atDMAaddress)		;HL -> User App address to get the 128 byte record from
			LD		BC,128
			LD		A,H
			CP		CommonBankHighByte
			JR		NC,$F				;it's in Common, tranfer method is slightly different

			LDIR						;move a 128 byte record

			SUB		A				;tell BDOS that no errors occurred (if exiting to BDOS)
			RET.L


$$:			LD		B,C				;move the byte count to B
$$:
			LD.S		A,(HL)
			LD		(DE),A				;guaranteed to always be pointing to Common
			INC		HL
			INC		DE
			DJNZ		$B
	
			SUB		A				;tell BDOS that no errors occurred (if exiting to BDOS)
			RET.L



;	Condition 2  -write to the first record of an unallocated block

Write1stUnAllo:
			CALL.IL		FlushBuffer			;if there is anything of value in WrBuffer, rid of it now

			RET.L		NZ

			LD		HL,(IX +CurrentReadSector)
			CP		A
			SBC		HL,DE
			JR		NZ,NameWrBuffer			;it isn't the same sector as what's in RdBuffer

			LD		HL,-1
			LD		(IX +CurrentReadSector),HL	;to make it impossible to match

			JR		NameWrBuffer			;ignore what is already there & copy the record into the write buffer



;	Condition 1  -write to the directory or floppy, treat as ordinary write deferred, but with timeout

SetBufTimer:		LD		(IX+WrBufTimer),UndfrWrTimeout	;set the write buffer timeout to 7 seconds
			RET.L


FlushDrive:		LD		IX,(CurrentXDV)
		
FlushBuffer:		SUB		A,A				;zero out A
			BIT		0,(IX +WrBufActive)
			RET.L		Z				;this drive doesn't need flushing

			PUSH		DE				;save what might be ReqPhysSect

			LD		DE,(IX +CurrentWriteSector)

			LD		HL,(IX +WriteBufferBaseAdr)


;	this is the only place where CFwrite is called !

			CALL.IL		CFwrite				;HL -> buffer and DE containing the physical sector number		

			POP		DE

			LD		(IX +WrBufActive),False		;Write Buffer is marked Inactive
			LD		(IX +WrBufTimer),True		;Write Buffer Timer is set to inducate Not Active
			RET.L						;return with A set to whatever return status



	external	UserMemSeg

;	set the atDMAbank variable so that the record transfer takes place in the proper bank
;	UserMemSeg is set by RESBDOS just before it CALLs BNKBDOS

;	Enter	B,DE = CP/M 128 byte record number	C = Write type
;
RWinit:			LD		IY,ReqPhysSect
			LD		(IY +0),DE
			LD		(IY +2),B			;ReqPhysSect now has absolute 128 byte record number from BNKBDOS

			LD		A,E
			AND		(FlashBuffSize /128) -1		;mask off the unwanted bits

			LD		D,128				;put 128 in D
			LD		E,A
			MLT		DE				;muliply the processed LSB by 128
			LD		(LogicalRecordOffset),DE 	;this is the index inside the Flash buffer


			LD.SIS		A,(UserMemSeg & %FFFF)		;returns with the user bank in A -a copy of PD MemSeg (Bank#)
			INC		A
			JR		Z,SysAdjusted			;MemSeg is FF for Resdent process

			DEC		A				;MemSeg is 00 for System Bank or Common, or has User Bank #

SysAdjusted:		OR		A,SystemRAMbase			;System Bank and all User Banks are in C00000 -C7FFFF
			LD		(atDMAbank),A			;Upper byte has been calculated for ADL LDIRs


;	since atDMAbank only needs to be merged with the Upper byte, it need not be looked at


;	now process the 128 byte record number into the 512 byte Flash record to read with multisector count of 4

;	compute the values for ReqPhysSect and LogRecOff

;	perform a /4 because 512 byte records means there are 1/4 as many flash device records as MP/M records

			SRL		(IY +2)
			RR		(IY +1)
			RR		(IY +0)				;/2

			SRL		(IY +2)
			RR		(IY +1)
			RR		(IY +0)				;/4


;	get processed 512 byte record within selected drive ReqPhysSect into DE

			LD		DE,(IY +0)		

			LD		A,~((FlashBuffSize /512) -1)
			AND		E
			LD		E,A				;force these bits to 0 because each 2048 buffer has 4 512 byte records


;	Now add the drive offset

			LD		IX,(CurrentXDV)			;IX -> to the current XDV . Set by SelectDisk

			LD		HL,(IX +DriveOffset)
			ADD		HL,DE
			EX		DE,HL				;DE now has 512 byte sector within entire Flash device
			LD		(ReqPhysSect),DE
			RET.L						;now exit the full sector# in DE and IX -> current XDV


atDMAaddress:		ds	2					;user DMA address
atDMAbank:		ds	1					;Upper byte

atSector:		ds	1					;sector number
atTrack:		ds	1					;track number

ReqPhysSect:		ds	3					;sector number to read from memory device

LogicalRecordOffset:	ds	1					;logical 128 byte CP/M record offset into buffer
			db	128
			db	00

WriteType:		ds	1					;passed parameter from BDOS
CurrentXDV:		ds	3					;24bit
CurrentDPH:		ds	3

CFregister0		dw24	%002010		;%002000
CFregister1		dw24	%002011		;%002001
CFregister7		dw24	%002017		;%002007




;	Compact Flash Read Sector routine

;	Enter:	in ADL mode:	DE = 24-bit sector to read	HL = 24-bit address of buffer to transfer from CF to
;	Exit:	Z = success, NZ = failure with A = failure bits


CFread:			PUSH		HL				;save buffer address
			LD		HL,ReadSectorsCmdBlock +2	;point one past the sector count in the command block

			LD		(HL),DE				;write the 24 bit sector number into the command block
			DEC		HL
			DEC		HL				;point HL to base of command block
			CALL.IL		SendCmdBlock			;send a Read command

			LD		IYL,FlashBuffSize /512		;# of 512 bytes sectors in the buffer
			POP		HL				;get back buffer address and put it into HL

;	Read Block of CF data

;	Enter:	after Read Command has been sent
;		DE = buffer address

;	Exit:	Z = success

	external	CFreadBuffer
	external	CFwriteBuffer

	.comment	"
			LD		HL,(CFregister0)		;HL -> CF data register

NextSectorRead:		LD		BC,(CFregister7)		;BC -> CF status register

$$:			LD		A,(BC)
			XOR		A,%58				;flip RDY and DSC and DRQ
			JR		NZ,$B				;wait for BSY false and DRQ true

			LD		BC,512				;# of bytes /sector to read

$$:			LDI
			DEC		HL				;keep HL -> constant
			JP		PE,$B

			DEC		IYL
			JR		NZ,NextSectorRead

			LD		BC,(CFregister7)		;look at compeletion status
			LD		A,(BC)
			BIT		0,A
			JR		NZ,CFerror

			SUB		A,A
			RET.L

	"

			LD		DE,(CFregister0)		;HL -> CF data register 0

NextSectorRead:		LD		BC,(CFregister7)		;BC -> CF status register 7

$$:			IN		A,(BC)
			XOR		A,%58				;flip RDY and DSC and DRQ
			JR		NZ,$B				;wait for BSY false and DRQ true

			LD		BC,512				;# of bytes /sector to read

			DI						;interrupts must be disabled here to prevent interference with SCC ports
			INIRX						;keep HL -> constant
			EI

			DEC		IYL
			JR		NZ,NextSectorRead

			LD		BC,(CFregister7)		;look at compeletion status
			IN		A,(BC)
			BIT		0,A
			JR		NZ,CFerror

			SUB		A,A
			RET.L




;	Compact Flash Read Sector routine

;	Enter:	in ADL mode
;		DE = 24-bit sector to read
;		HL = 24-bit address of buffer to transfer to the CF from

;	Exit:	Z = success, NZ = failure with A = failure bits

;	public		CFwrite

CFwrite:		PUSH		HL				;save the buffer address
			LD		HL,WriteSectorsCmdBlock +2

			LD		(HL),DE				;write the 24 bit sector number into the command block
			DEC		HL
			DEC		HL
			CALL.IL		SendCmdBlock			;send Write command

			LD		IYL,FlashBuffSize /512		;# of 512 byte sectors
			POP		HL				;get back the buffer address into HL



;	Write Block of CF data

;	Enter:	IYL = # of sectors (from command block)	after Read Command has been sent
;		HL = buffer address
;	Exit:	Z = success
	.comment	"

			LD		DE,(CFregister0)		;DE -> CFdata register

NextSectorWrite:	LD		BC,(CFregister7)		;BC -> CF status register

$$:			LD		A,(BC)
			XOR		A,%58				;flip RDY and DSC and DRQ
			JR		NZ,$B				;wait for BSY false and DRQ true

			LD		BC,512				;# of bytes per sector

$$:			LDI
			DEC		DE				;keep -> CF data register constant
			JP		PE,$B

			DEC		IYL
			JR		NZ,NextSectorWrite

			LD		BC,(CFregister7)		;look at compeletion status
			LD		A,(BC)
			BIT		0,A
			JR		NZ,CFerror

			SUB		A,A
			RET.L


CFerror:		SUB		A,A
			INC		A
			RET.L
	"


			LD		DE,(CFregister0)		;DE -> CFdata register

NextSectorWrite:	LD		BC,(CFregister7)		;BC -> CF status register

$$:			IN		A,(BC)
			AND		A,%88				;mask off all but BUSY and DRQ
			XOR		A,%08				;flip RDY and DSC and DRQ
			JR		NZ,$B				;wait DRQ

			LD		BC,512				;# of bytes per sector

			DI						;interrupts must be disabled here to prevent interference with SCC ports
			OTIRX						;DE -> CF data register0 constantly
			EI

			DEC		IYL
			JR		NZ,NextSectorWrite

			LD		BC,(CFregister7)		;look at compeletion status
			
			IN		A,(BC)
			BIT		0,A
			JR		NZ,CFerror

			SUB		A,A
			RET.L


CFerror:		LD		E,A				;copy Register 7 status to E
			LD		BC,(CFregister1)
			IN		A,(BC)				;get Register 1 error details
			JR		$				;freeze CPU here or otherwise commment out to report failure to OS

			SUB		A,A
			INC		A
			RET.L



;	Status & Alternate Status Registers
;	Send command block to CF device

;	Step 1: check that CF drive is both Ready, Not Busy and CF Ready
;	Step 2: write to all CF registers

;	Enter	HL -> base of Command Block

	.comment	"
SendCmdBlock:		LD		DE,(CFregister1)	;point to base of CF Command Registers
			LD		BC,(CFregister7)	;point to status register

$$:			LD		A,(BC)
			XOR		A,%51	;%50			;toggle RDY, and DSC If BUSY, DWF, CORR, DRQ, CORR, IDX or ERR are set, it's fatal here
			JR		NZ,$B			;wait for CF to indicate it's ready and NOT busy

			LD		BC,7			;7 byte command blocks
			LDIR
			RET.L
	"


SendCmdBlock:		LD		BC,(CFregister7)	;point to status register

$$:			IN		A,(BC)

			XOR		A,%50			;toggle RDY, and DSC If BUSY, DWF, CORR, DRQ, CORR, IDX or ERR are set, it's fatal here
			JR		NZ,$B			;wait for CF to indicate it's ready and NOT busy

			LD		DE,(CFregister1)	;DE -> base of CF commamnd registers
			LD		BC,7			;7 byte command blocks

			DI
			OTI2R					;interrupts must be disabled here to prevent interference with SCC ports
			EI

			LD		BC,(CFregister7)	;point to status register
$$:			IN		A,(BC)
			bit		7,a
			jr		nz,$B			;wait for Busy to clear

;	LD	E,A
;	LD	BC,(CFregister1)
;	IN	A,(BC)
;	jr	$
			RET.L


ReadSectorsCmdBlock:	db		00			;Feature
			db		FlashBuffSize /512	;Sector Count
			db		00			;LBA low byte
			db		00			;LBA middle byte
			db		00			;LBA high byte
			db		%E0			;permanently select drive and set LBA mode
			db		%20			;Read Sectors Command

WriteSectorsCmdBlock:	db		00			;Feature
			db		FlashBuffSize /512	;Sector Count
			db		00			;LBA low byte
			db		00			;LBA middle byte
			db		00			;LBA middle byte
			db		%E0			;permanently select drive and set LBA mode
			db		%30			;Write Sectors Command

	comment	"

	unused Compact Flash Commands
SetFeaturesCmdBlock:	db		05			;Enable Advanced Power Management
			db		%FE			;maximum performance
			db		00
			db		00
			db		00
			db		00
			db		%EF			;Set Features Command

SetIdleCmdblock:	db		00
			db		06			;Sector Count: 6 = idle time of 30 seconds
			db		00
			db		00
			db		00
			db		%E0			;permanently select drive and set LBA mode
			db		%E3			;Set Idle Command
	
ReadMultipleCmdBlock:	db		00			;Feature
			db		04			;Sector Count
			db		00			;LBA low byte
			db		00			;LBA middle byte
			db		00			;LBA high byte
			db		%E0			;permanently select drive and set LBA mode
			db		%C4			;Read Multiple Command

WriteMultipleCmdBlock:	db		00			;Feature
			db		041			;Sector Count
			db		00			;LBA low byte
			db		00			;LBA middle byte
			db		00			;LBA middle byte
			db		%E0			;permanently select drive and set LBA mode
			db		%C5			;Write Multiple Ccommand

;RequestSenseCmdBlock:	db		00
;			db		00
;			db		00
;			db		00
;			db		%A0			;select drive
;			db		03			;Request Sense Command

;IdentifyDriveCmdBlock:	db		00
;			db		00
;			db		00
;			db		00
;			db		00			;select drive
;			db		%EC			;Request Sense Command

	
SetMultipleCmdBlock:	db		00
			db		04			;specifying to read 4 512 byte sectors at a time
			db		00
			db		00
			db		00
			db		%E0			;permanently select drive and set LBA mode
			db		%C6			;Set Multiple Mode command
	
	"

	END
