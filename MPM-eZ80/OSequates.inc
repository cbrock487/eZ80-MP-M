	include		ez80f91.inc				;this has the eZ80 register equates

	define		System_Bank, space = RAM
	define		Common_Bank, space = RAM
	define		ROMstart, space = ROM			;place the reset code in ROM @ address 000000h and 100000h

MBASE_load		equ	%80	 ;use C0 for C000 common base and 80 for E000 common base

False			equ	0
True			equ	~ False
Z80_mode		equ	0
ADL_mode		equ	1
UseCS0chipSelect	equ	True				;True when using CSX, Flase when using CS3 on my Ez80 expansion board

ValidNextProcessCheck	equ	False				;valid next process address checker in Dispatcher
ValidRETIaddressCheck	equ	False				;valid next return from interrupt address check in serial IO interrupt routine
Check4ValidRLR		equ	False

NewFlagLogic		equ	True				;False supports MPMSTAT
NewConsoleMgmtLogic	equ	False				;in XDOS
RandomLEDpattern	equ	True				;choose between random or one pixel at a time pattern
UsePD_Flags		equ	False				;transition from using 0000 in a PD_Link to a separate bit flag inside a PD for an instantaneous way to set/check status of a PD being at the end of a linked list
UseRLR.24		equ	True
UseResBDOSforXIOScons	equ	False				;False = make direct XIOS calls, True = convert to BDOS console calls

RespectCPM		equ	True				;enables Dispatch for Constat calls
BuildCPMjumpTable	equ	True
ExpandTabSupp		equ	False				;if all terminals support tabs, set false

SystemRAMbase		equ	%C0				;Upper byte of 24-bit address. RAM at C00000 -C7FFFF is used

BasePageImage		equ	%C10000				;User Bank 1
SystemDataPage		equ	%FF00
CommonBankHighByte	equ	%E0				;E0
CommonBankBase16	equ	%E000				;E000
CommonBase24		equ	%C0E000				;C0E000
SystemDataBase		equ	CommonBase24 | SystemDataPage	;24-bit address of where to copy SystemDataPage at init time

Console_Buffers_Bank	equ	%C70000				;%B80000

FlashBuffSize		equ	2048
FlashBuffBase		equ	%B80000				;%C70000	
DriveSize		equ	131070				;number of 512 byte records per logical MP/M drive
OSversion		equ	%0130				;0130 for MPM, 0030 for CP/M Plus, 0022 for CP/M 2.2

NumMemSegs		equ	7
NumOfFlags		equ	16
NumOfConsoles		equ	6				;set for number of consoles supported
NumOfList		equ	1
LockListSize		equ	NumOfListItems	* 10		;10 bytes per entry	600h
SystemDrive		equ	'F' - %40				;
EnableCPMbits		equ	False				;enable CP/M compatiblity bits in FCBs
UseSystemDrive		equ	False

MaxLockedRecords	equ	16
MaxOpenFiles		equ	128
NumOfListItems		equ	144


;		XDOS equates

;	Process Descriptor PD_Status values

Ready_To_Run		equ	0
DeQueueing		equ	1
EnQueueing		equ	2
Flag_Waiting		equ	4
Delaying		equ	5
Set_List		equ	6
Terminate		equ	7	
Set_Priority		equ	8
Dispatch		equ	9
Attach_Console		equ	10
Detach_Console		equ	11
Set_Console		equ	12
Attach_List		equ	13
Detach_List		equ	14


;	Process Descriptor offsets	-for use in both HL offset arithmetic and IX & IY offsets

PD_Link			equ	0
PD_Status		equ	2
PD_Priority		equ	3
PD_SPS_save		equ	4		;16 bit
PD_name_0		equ	6
PD_name_1		equ	7
PD_name_2		equ	8
PD_name_3		equ	9
PD_name_4		equ	10
PD_name_5		equ	11
PD_name_6		equ	12
PD_name_7		equ	13
PD_List_Console		equ	14
PD_MemSeg		equ	15
PD_Delay_Parameter	equ	16
PD_Thread		equ	18
PD_DMA			equ	20
PD_Drive_User		equ	22
PD_Dir_Count		equ	23
PD_Search_Length	equ	25
PD_SearchA		equ	26
PD_Drives_Accessed	equ	28
PD_Compatibility_Bits	equ	29
PD_AF_save		equ	30
PD_BC_save		equ	33
PD_DE_save		equ	36
PD_HL_save		equ	39
PD_IX_save		equ	42
PD_IY_save		equ	45
PD_String_Delimeter	equ	48		;new to MP/M -copied from CP/M Plus, String Delimeter for Function 9 Print String
PD_Flags		equ	49		;Process Descriptor status flags
PD_MultiSec_Count	equ	50
PD_PD_count		equ	51		;This is the maximum DRI-specified Process Descriptor size

PD_SPL_save		equ	52		;from here on are my extensions to the PD
PD_AF_prime_save	equ	55
PD_BC_prime_save	equ	58
PD_DE_prime_save	equ	61
PD_HL_prime_save	equ	64

PDsize			equ	67


;	PD_Flags bit assignments

EndOfPD_LinkedList	equ	0		;replaces PD_Link = 0000 0=not end of list, 1=endof linked list
EndOfPD_Thread		equ	1



;	Memory Descriptor offsets

MD_Base			equ	0
MD_Size			equ	1
MD_Attribute		equ	2
MD_Bank			equ	3


;	QCB	Linked Queue Control Block elements

QCB.Queue_Link		equ	0
QCB.Name_0		equ	2		;ASCII name of queue - 8 bytes
QCB.Name_1		equ	3
QCB.Message_Length	equ	10
QCB.Nmb_Msgs		equ	12
QCB.DQPH		equ	14
QCB.NQPH		equ	16
QCB.Message_Count	equ	22
QCB.Message_Head	equ	18
QCB.Message_Tail	equ	20
QCB.Buffer_Head		equ	22
QCB.Buffer		equ	24		;n bytes: msg lengtht times number of messages


;	QCB	Circular Queue Control Block elements

;QCB.Queue_Link		equ	0
;QCB.Name_0		equ	2
;QCB.Message_Length	equ	10
;QCB.Nmb_Msgs		equ	12
;QCB.DQPH		equ	14
;QCB.NQPH		equ	16s
QCB.Message_In		equ	18		; -unique to Circular Queues
QCB.Message_Out		equ	20		; -unique to Circular Queue
;QCB.Message_Count	equ	22
;QCB.Buffer		equ	24		;n bytes: msg length times number of messages


;	UQCB	User Queue Control Block elements

UQCB.Pointer		equ	0		;address of queue during Open Queue operation
UQCB.Message_Pointer	equ	2		;address of user buffer
UQCB.Name		equ	4		;ASCII name of queue - 8 bytes



;	Assignment Parameter Block offsets

APB_Console		equ	0
APB_Name		equ	1
APB_Match_Status	equ	9



;	.comment 	"
;	memory-mapped I/O addresses for Compact Flash chip
;	CF REG pin 44 is tied to Vdd on both CF0 and CF1
;	CF A10 pin 8 comes from CPU A12

	IF	UseCS0chipSelect

;CFregister0		equ	%400000
;CFregister1		equ	%402001;%400001
;CFregister2		equ	%400002
;CFregister3		equ	%400003
;CFregister4		equ	%400004
;CFregister5		equ	%400005
;CFregister6		equ	%400006
;CFregister7		equ	%402007		;%400007
;CFregister8		equ	%401008
;CFregister9		equ	%401009


;CF0			equ	%400000
;CF0_A10			equ	%402000	;%401400	;%401000

;CF1			equ	%402000
;CF1_A10			equ	%403000
;CFinput			equ	%408000
CFoutput0		equ	%002050		;%40A000
;CFoutput1		equ	%40C000



;	memory-mapped I/O addresses for SCC chips

SCC0_B_Command		equ	%002020			;%404000
SCC0_B_Data		equ	%002021			;%404001

SCC0_A_Command		equ	%002022			;%404002
SCC0_A_Data		equ	%002023			;%404003

SCC1_B_Command		equ	%002030			;%406000
SCC1_B_Data		equ	%002031			;%406001

SCC1_A_Command		equ	%002032			;%406002
SCC1_A_Data		equ	%002033			;%406003



	ELSE

;	memory-mapped I/O addresses for Compact Flash chip

;CFregister0		equ	%E00000
;CFregister1		equ	%E00001
;CFregister2		equ	%E00002
;CFregister3		equ	%E00003
;CFregister4		equ	%E00004
;CFregister5		equ	%E00005
;CFregister6		equ	%E00006
;CFregister7		equ	%E00007
;CFregister8		equ	%D01008
;CFregister9		equ	%D01009


;CF0			equ	%E00000
;CF0_A10			equ	%E01000
;CF1			equ	%D02000
;CF1_A10		equ	%D03000
;CFinput			equ	%E08000
CFoutput0		equ	%E0A000
;CFoutput1		equ	%E0C000


;	memory-mapped I/O addresses for SCC chips

SCC0_B_Command		equ	%E04000
SCC0_B_Data		equ	%E04001

SCC0_A_Command		equ	%E04002
SCC0_A_Data		equ	%E04003

SCC1_B_Command		equ	%E06000
SCC1_B_Data		equ	%E06001

SCC1_A_Command		equ	%E06002
SCC1_A_Data		equ	%E06003

	ENDIF

;	SCC register equates

WR0			equ	0
WR1			equ	1
WR2			equ	2
WR3			equ	3
WR4			equ	4
WR5			equ	5
WR6			equ	6
WR7			equ	7
WR8			equ	8
WR9			equ	9
WR10			equ	10
WR11			equ	11
WR12			equ	12
WR13			equ	13
WR14			equ	14
WR15			equ	15


;	there is no known syntax that the assembler accepts to assemble LD.xxx   R,(HL) e.g,LD.S	C,(HL)
;	the lead-in byte for LD.SIL and (all other short forms) is incorrectly assigned by the assembler as "52FD".
;	52 is incorrect; it's a diffrent lead-in opcode for other instructions.Use only when all legitimate suffix forms are rejected

LDsil:	macro	reg1,reg2
	db	52h
	LD	reg1,reg2
	endmac  LDsil


;	While we are at it, the equivalent for ADD  A,(HL), ADC  A,(HL), SUB  A,(HL) and SBC  A,(HL) require LD.SIL to assemble.
;	The tables in the assembler are missing most for short form suffix support for the above instructions


Switch_Bank:	macro
		OR		A,SystemRAMbase
		LD		MB,A			;2T		;change MBASE to the new bank, but only if in ADL mode
		OUT0		(RAM_ADDR_U),A		;4T		;MP/M Common bank is moved on top of new MBASE
		endmac


OffsetHL:		macro
	;	PUSH	AF
		LD		A,D
		ADD		A,L
		LD		L,A
		LD		A,00
		ADC		A,H
		LD		H,A
	;	POP	AF
		endmac
