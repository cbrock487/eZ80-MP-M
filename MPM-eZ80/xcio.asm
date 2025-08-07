;		subttl	XIOS character I/O module for eZ80 MP/M II


	.comment "

26 Feb 2025 update:

This is the version that is I/O mapped, uses CPU I/O instructions for the SCC. Prior version used CSX on the eZ80 Dev Kit host board that is derived from
CS0. The SCCs are referenced with memory instructions that version.

Dec 2023 update:


I had an interest to change the serial ports design so that one can connect up cables to the DB9 ports straight up without having to use custom adapters.

First, hardware changes were made: I added input and ouput lines to fully comply with a standard DTE port. CD and RI aren't supported, but then these aren't commonly 
supported anymore since modem-specific applications such as bulletin boards aren't used anymore.

Then I discovered that when putting the SCC in Auto Enables handshake mode, DCD inhibits the SCC Receiver when incoming hardware handshake controls are needed 
to control just the Transmitter. So, I disabled the Auto Enables feature and implemented Ext/Status Change interrupt routines to take over control of hardware
handshaking

Per RS-232 specs, in ordinary applications, one side of a connection is supposed to be a DTE and the other a DCE.Ordinary RS-232 serial cables are wired
for this. I changed the DB-25 end on Wyse terminals to use the DCE port instead of its DTE port. -no customer adapter is required amd either or both CTS and DSR
can be used for flow control handshaking.

USB serial ports, like PC serial ports are always implemented as DTE ports. The RS-232 spec solution supports DTE to DTE connections with Null Modem adapters. All
Null Modem adapters as well as RS-232 serial 'Modem' cables are all wired exactly the same. To connect any of these SCC serial ports to a USB serial requires only
a Null Modem adapter.

I also changed the source PCLK for the SCC to an oscillator of 18.432 Mhz. This supports all serial port rates up to 115,200 bps with 0% bit rate error.


	Theory of operation for this serial driver.

Features:

*	100% interrupt driven (event driven)

*	characters are stored in a ring buffer utilizing separate In & Out tracking pointers

*	variable-size buffers on a per-port basis and can be any power of 2 size up to 65,535 bytes. Console input buffers can be small and modem buffers can be huge

*	100% of code and data is in system bank or anywhere in RAM, eliminating memory usage in common memory

*	Begining address of any buffer need not start at any specifc address boundry

*	Buffer threshhold is settable on a per-buffer basis


The older serial port driver this replaces had these limitations:

Although buffers were stored in system bank, all code was contained in common memory.
Buffer addresses had to be located on address boundries.
All buffers had to be the same size.
Buffer size was limited to 256 bytes.
Although buffer overruns did no damage, they weren't logged at all.
Buffer threshhold was fixed as the same for all buffers


Operation & rules:

Buffer addresses are built dynamically at each usage and not actually stored in memory. This is because the indexing offset is
masked to insure that the pointer is never out of range.

The size of any buffer has to be a power of 2: 16, 32,1024, etc thru 65,535.

		"

	nolist
	include		OSequates.inc
	list

	external	ReadyListRoot,Dispatcher,DoFlagSet,DoFlagWait,Xdos.ADL,XdosIX.ADL

	public		SCCinit,UART0intr,UART1intr,SCC0intr,SCC1intr



;	Buffer size equates

Con0rxBufSize		equ	32
Con1rxBufSize		equ	32
Con2rxBufSize		equ	32
Con3rxBufSize		equ	32
Con4rxBufSize		equ	32
Con5rxBufSize		equ	1024

Con0txBufSize		equ	1024
Con1txBufSize		equ	1024
Con2txBufSize		equ	1024
Con3txBufSize		equ	1024
Con4txBufSize		equ	1024
Con5txBufSize		equ	1024



;	ring buffers

	COMMENT	"

Con0txBuffer		equ	Console_Buffers_Bank			;Console_Buffers_Bank defined in OSopts.equ
Con0rxBuffer		equ	Con0txBuffer +Con0txBufSize

Con1txBuffer		equ	Con0rxBuffer +Con0rxBufSize
Con1rxBuffer		equ	Con1txBuffer +Con1txBufSize

Con2txBuffer		equ	Con1rxBuffer +Con1rxBufSize
Con2rxBuffer		equ	Con2txBuffer +Con2txBufSize

Con3txBuffer		equ	Con2rxBuffer +Con2rxBufSize	
Con3rxBuffer		equ	Con3txBuffer +Con3txBufSize

Con4txBuffer		equ	Con3rxBuffer +Con3rxBufSize
Con4rxBuffer		equ	Con4txBuffer +Con4txBufSize

Con5txBuffer		equ	Con4rxBuffer +Con4rxBufSize	
Con5rxBuffer		equ	Con5txBuffer +Con5txBufSize

	"

FIFO_variables_size			equ	55


;		index offset equates

Tx_XDOS_Flag_number			equ	0
Rx_XDOS_Flag_number			equ	1

Tx_Data_Register			equ	2
Rx_Data_Register			equ	5
Interrupt_Enable_Register		equ	8
Interrupt_Identification_Register	equ	11
Modem_Status_Register			equ	14
Line_Status_Register			equ	17
SCC_Command_Register			equ	17

Tx_buffer_size_mask			equ	20
Tx_buffer_threshold			equ	23			;threshold -used only for transmitters	
Tx_buffer_base_address			equ	26
Tx_in_index				equ	29			;buffer insert pointer
Tx_out_index				equ	32			;buffer retrieve pointer
Tx_character_count			equ	35
Tx_FIFO_capacity			equ	38
Tx_FIFO_count				equ	39

Rx_buffer_size_mask			equ	40
Rx_buffer_base_address			equ	43
Rx_in_index				equ	46			;RX buffer insert pointer
Rx_out_index				equ	49			;Rx buffer retrieve pointer
Rx_character_count			equ	52


	section		ROMstart					;locate this initialization code in ROM

	.assume 	ADL = ADL_mode


;	initialize the Zilog SCCs. The eZ80's serial ports are initialized at the same time all other internal CPU devices are initialized, located in AXIOS.ASM

SCCinit:		LD		A,4				;number of register blasts in the table
			LD		HL,SCCinitTable
			LD		B,00				;upper part of the byte counter

Register_blast:		LD		DE,(HL)				;read in the I/O port address from the table, working with 16-bit I/O addresses now
			INC		HL
			INC		HL
			INC		HL
			LD		C,(HL)				;load B with the byte count
			INC		HL
			OTIRX						;read in the reigster value from the table and write it to the I/O port in DE

			DEC		A
			JR		NZ,Register_blast

			RET


SCCinitTable:		dw24		SCC0_A_Command
			db		2 *12				;12 register loads
			db		WR9,%C0				;Force Harware Reset, Master Int Enable, Vector Includes Status
			db		WR4,%44				;X16 Clock Mode,1 Stop Bit
			db		WR5,%EA				;DTR true, 8 bits per char, Tx Enable, RTS True
			db		WR1,%13				;Int On All Rx Characters, Tx Enable and Ext Int Enable
			db		WR15,%28			;CTS IE, DCD IE, Point to WR7' (next)
			db		WR7,%60				;WR7': Extended Read Enable (ESCC only; 85C30 is different)
			db		WR11,%50			;Rx Clk = BR output  Tx Clk = BR output
			db		WR12,03				;14 low byte of baud rate generator, 03 = 115,200 bps using 18.432 mHz source
			db		WR13,00				;high byte baud rate generator
			db		WR14,03				;BR source is PCLK, BR enable
			db		WR3,%C1				;Rx 8 bits, Auto Enables off, Rx enable
			db		WR2,00				;Interrupt Vector

			dw24		SCC0_B_Command
			db		2 *11				;11 register loads
			db		WR4,%44				;X16 Clock Mode,1 Stop Bit
			db		WR5,%EA				;DTR true, 8 bits per char, Tx Enable, RTS True
			db		WR1,%13				;Int On All Rx Characters, Tx Enable and Ext Int Enable
			db		WR15,%28			;CTS IE, DCD IE
			db		WR7,%60				;WR7': Extended Read Enable (ESCC only; 85C30 is different)
			db		WR11,%50			;Rx Clk = BR output  Tx Clk = BR output
			db		WR12,03				;14 low byte of baud rate generator, 03 = 115,200 bps using 18.432 mHz source
			db		WR13,00				;high byte baud rate generator: for 18.4320 mHz
			db		WR14,03				;BR source is PCLK, BR enable
			db		WR3,%C1				;Rx 8 bits, Auto Enables off, Rx enable
			db		WR9,09				;Master Int Enable is set, VIS is se. Software IAck not set

			dw24		SCC1_A_Command
			db		2 *12				;12 register loads
			db		WR9,%C0				;Force Harware Reset, Master Int Enable, Vector Includes Status
			db		WR4,%44				;X16 Clock Mode,1 Stop Bit
			db		WR5,%EA				;DTR true, 8 bits per char, Tx Enable, RTS True
			db		WR1,%13				;Int On All Rx Characters, Tx Enable and Ext Int Enable
			db		WR15,%28			;CTS IE, DCD IE, Point to WR7' (next)
			db		WR7,%40				;WR7': Extended Read Enable Tx FIFO Empty (ESCC only; 85C30 is different)
			db		WR11,%50			;Rx Clk = BR output  Tx Clk = BR output
			db		WR12,03				;14 low byte of baud rate generator, 03 = 115,200 bps using 18.432 mHz source 08 = 57,600
			db		WR13,00				;high byte baud rate generator
			db		WR14,03				;BR source is PCLK, BR enable
			db		WR3,%C1				;Rx 8 bits, Auto Enables off, Rx enable
			db		WR2,00				;Interrupt Vector

			dw24		SCC1_B_Command
			db		2 *11				;11 register loads
			db		WR4,%44				;X16 Clock Mode,1 Stop Bit
			db		WR5,%EA				;DTR true, 8 bits per char, Tx Enable, RTS True
			db		WR1,%13				;Int On All Rx Characters, Tx Enable and Ext Int Enable
			db		WR15,%28			;CTS IE, DCD IE
			db		WR7,%60				;WR7': Extended Read Enable (ESCC only; 85C30 is different)
			db		WR11,%50			;Rx Clk = BR output  Tx Clk = BR output
			db		WR12,13				;14 low byte of baud rate generator, 03 = 115,200 bps using 18.432 mHz source 13= 38400, 58=9600
			db		WR13,00				;high byte baud rate generator: for 18.4320 mHz
			db		WR14,03				;BR source is PCLK, BR enable
			db		WR3,%C1				;Rx 8 bits, Auto Enables off, Rx enable
			db		WR9,09				;Master Int Enable is set, VIS is se. Software IAck not set


;	Transmit and Receive fifo variables	Each entry supports both transmit and receive for the same console

	section		System_Bank					;code is currently in System Bank, buffers are located at BF0000

Con0txBuffer		ds	Con0txBufSize				;these consume less than 4K in System Bank
Con0rxBuffer		ds	Con0rxBufSize

Con1txBuffer		ds	Con1txBufSize
Con1rxBuffer		ds	Con1rxBufSize

Con2txBuffer		ds	Con2txBufSize
Con2rxBuffer		ds	Con2rxBufSize

Con3txBuffer		ds	Con3txBufSize	
Con3rxBuffer		ds	Con3rxBufSize

Con4txBuffer		ds	Con4txBufSize
Con4rxBuffer		ds	Con4rxBufSize

Con5txBuffer		ds	Con5txBufSize	
Con5rxBuffer		ds	Con5rxBufSize


FIFO_variables_table:
UART0_FIFO_variables:	db		3				;Console 0 XDOS Tx flag number
			db		4				;Console 0 XDOS Rx flag number

			dw24		UART0_THR
			dw24		UART0_RBR
			dw24		UART0_IER
			dw24		UART0_IIR
			dw24		UART0_MSR
			dw24		UART0_LSR

			dw24		Con0txBufSize -1		;Tx buffer size mask  -needs to be a power of 2 minus 1 (7, 15, 31, 63, etc)
			dw24		Con0txBufSize /32		;buffer size threshold
			dw24		Con0txBuffer			;base address of Tx ring buffer for this port
			dw24		000000				;Tx ring buffer IN pointer
			dw24		000000				;Tx ring buffer OUT pointer
			dw24		000000				;quantity of characters in Tx ring buffer
			db		16				;Tx_FIFO_capacity
			ds		1				;Tx_FIFO_count

			dw24		Con0rxBufSize -1		;Rx buffer size mask  -needs to be a power of 2 minus 1 (7, 15, etc)
			dw24		Con0rxBuffer			;base address of Rx ring buffer for this port
			dw24		000000				;Rx ring buffer IN pointer
			dw24		000000				;Rx ring buffer OUT pointer
			dw24		000000				;quantity of characters in Rx ring buffer character


UART1_FIFO_variables:	db		5				;Console 1 XDOS Tx flag number
			db		6				;Console 1 XDOS Rx flag number

			dw24		UART1_THR			;Tx Holding Register
			dw24		UART1_RBR			;Rx Buffer Register
			dw24		UART1_IER			;Interrupt Enable Register
			dw24		UART1_IIR			;
			dw24		UART1_MSR
			dw24		UART1_LSR

			dw24		Con1txBufSize -1		;Tx buffer size mask  -needs to be a power of 2 minus 1 (7, 15, 31, 63, etc)
			dw24		Con1txBufSize /32		;buffer size threshold
			dw24		Con1txBuffer			;base address of Tx ring buffer for this port
			dw24		000000				;Tx ring buffer IN pointer
			dw24		000000				;Tx ring buffer OUT pointer
			dw24		000000				;quantity of characters in Tx ring buffer
			db		16				;Tx_FIFO_capacity
			ds		1				;Tx_FIFO_count

			dw24		Con1rxBufSize -1		;Rx buffer size mask  -needs to be a power of 2 minus 1 (7, 15, etc)
			dw24		Con1rxBuffer			;base address of Rx ring buffer for this port
			dw24		000000				;Rx ring buffer IN pointer
			dw24		000000				;Rx ring buffer OUT pointer
			dw24		000000				;quantity of characters in Rx ring buffer character


SCC0_A_FIFO_variables:	db		7				;Console 0 XDOS Tx flag number
			db		8				;Console 0 XDOS Rx flag number

			dw24		SCC0_A_Data
			dw24		SCC0_A_Data
			dw24		SCC0_A_Data
			ds		3
			ds		3
			dw24		SCC0_A_Command

			dw24		Con2txBufSize -1		;Tx buffer size mask  -needs to be a power of 2 minus 1 (7, 15, 31, 63, etc)
			dw24		Con2txBufSize /32		;buffer size threshold
			dw24		Con2txBuffer			;base address of Tx ring buffer for this port
			dw24		000000				;Tx ring buffer IN pointer
			dw24		000000				;Tx ring buffer OUT pointer
			dw24		000000				;quantity of characters in Tx ring buffer
			db		4				;Tx_FIFO_capacity
			db		0				;Tx_FIFO_count

			dw24		Con2rxBufSize -1		;Rx buffer size mask  -needs to be a power of 2 minus 1 (7, 15, etc)
			dw24		Con2rxBuffer			;base address of Rx ring buffer for this port
			dw24		000000				;Rx ring buffer IN pointer
			dw24		000000				;Rx ring buffer OUT pointer
			dw24		000000				;quantity of characters in Rx ring buffer character


SCC0_B_FIFO_variables:	db		9				;Console 1 XDOS Tx flag number
			db		10				;Console 1 XDOS Rx flag number

			dw24		SCC0_B_Data
			dw24		SCC0_B_Data
			dw24		SCC0_B_Data
			ds		3
			ds		3
			dw24		SCC0_B_Command

			dw24		Con3txBufSize -1		;Tx buffer size mask  -needs to be a power of 2 minus 1 (7, 15, 31, 63, etc)
			dw24		Con3txBufSize /32		;buffer size threshold
			dw24		Con3txBuffer			;base address of Tx ring buffer for this port
			dw24		000000				;Tx ring buffer IN pointer
			dw24		000000				;Tx ring buffer OUT pointer
			dw24		000000				;quantity of characters in Tx ring buffer
			db		4				;Tx_FIFO_capacity
			ds		1				;Tx_FIFO_count

			dw24		Con3rxBufSize -1		;Rx buffer size mask  -needs to be a power of 2 minus 1 (7, 15, etc)
			dw24		Con3rxBuffer			;base address of Rx ring buffer for this port
			dw24		000000				;Rx ring buffer IN pointer
			dw24		000000				;Rx ring buffer OUT pointer
			dw24		000000				;quantity of characters in Rx ring buffer character

SCC1_A_FIFO_variables:	db		11				;Console 0 XDOS Tx flag number
			db		12				;Console 0 XDOS Rx flag number

			dw24		SCC1_A_Data
			dw24		SCC1_A_Data
			dw24		SCC1_A_Data
			ds		3
			ds		3
			dw24		SCC1_A_Command

			dw24		Con4txBufSize -1		;Tx buffer size mask  -needs to be a power of 2 minus 1 (7, 15, 31, 63, etc)
			dw24		Con4txBufSize /32		;buffer size threshold
			dw24		Con4txBuffer			;base address of Tx ring buffer for this port
			dw24		000000				;Tx ring buffer IN pointer
			dw24		000000				;Tx ring buffer OUT pointer
			dw24		000000				;quantity of characters in Tx ring buffer
			db		4				;Tx_FIFO_capacity
			ds		1				;Tx_FIFO_count

			dw24		Con4rxBufSize -1		;Rx buffer size mask  -needs to be a power of 2 minus 1 (7, 15, etc)
			dw24		Con4rxBuffer			;base address of Rx ring buffer for this port
			dw24		000000				;Rx ring buffer IN pointer
			dw24		000000				;Rx ring buffer OUT pointer
			dw24		000000				;quantity of characters in Rx ring buffer character

SCC1_B_FIFO_variables:	db		13				;Console 1 XDOS Tx flag number
			db		14				;Console 1 XDOS Rx flag number

			dw24		SCC1_B_Data
			dw24		SCC1_B_Data
			dw24		SCC1_B_Data
			ds		3
			ds		3
			dw24		SCC1_B_Command

			dw24		Con5txBufSize -1		;Tx buffer size mask  -needs to be a power of 2 minus 1 (7, 15, 31, 63, etc)
			dw24		Con5txBufSize /32		;buffer size threshold
			dw24		Con5txBuffer			;base address of Tx ring buffer for this port
			dw24		000000				;Tx ring buffer IN pointer
			dw24		000000				;Tx ring buffer OUT pointer
			dw24		000000				;quantity of characters in Tx ring buffer
			db		4				;Tx_FIFO_capacity
			ds		1				;Tx_FIFO_count

			dw24		Con5rxBufSize -1		;Rx buffer size mask  -needs to be a power of 2 minus 1 (7, 15, etc)
			dw24		Con5rxBuffer			;base address of Rx ring buffer for this port
			dw24		000000				;Rx ring buffer IN pointer
			dw24		000000				;Rx ring buffer OUT pointer
			dw24		000000				;quantity of characters in Rx ring buffer character



;	C O N S O L E	IN P U T    R O U T I N E S

;	ALL console routines execute in ADL 24 bit mode, however, each can be CALLed by either Z80 mode or ADL mode code. Use suffixed CALL instructions.
;	All routines that have "ADL" appended to their labels here are required to be entered with suffixed CALLs

;	XIOS Console Input Status

;	Enter:	D = serial channel		Exit:	A = 00 if empty, FF if not. Z flag is set accordingly.

	public		ConsoleStatusADL, ConsoleInputADL, ConsoleOutputADL, ConOutStatusADL
	.assume		ADL = 1

ConsoleStatusADL:	LD		E,FIFO_variables_size		;MLT will zero Upper byte for ADD later
			MLT		DE				;multiply the size of the each set of variables by the Console number

			LD		IY,FIFO_variables_table		;24-bit load
			ADD		IY,DE				;calculate the 24-bit address of this channel's FIFO variables

			LD		BC,(IY +Rx_character_count)
			LD		A,C
			OR		B
			RET.L		Z				;there are no characters in receive buffer

			LD		A,255
			RET.L						;count > 0 so RETurn with A = FF and NZ = true


;	XIOS Console Input

;	Enter:	D = serial channel		Exit:	A = received character

ConsoleInputADL:	LD		E,FIFO_variables_size		;this 24-bit load takes care of Upper byte for ADD later
			MLT		DE				;multiply the size of the each set of variables by the Console number

			LD		IY,FIFO_variables_table		;24-bit load
			ADD		IY,DE				;calculate the 24-bit address of this channel's fifo variables

			LD		BC,(IY +Rx_character_count)
			LD		A,B
			OR		A,C
			JR		NZ,ConInReady


;	fall through to here when the receive buffer is empty. User process will be suspended until a character is received

ConInWait:		DI
			LD		E,(IY +Rx_XDOS_Flag_number)
			SET		7,(IY +Rx_XDOS_Flag_number)	;indicate the flag has been set
			LD		C,132				;XDOS Flag Wait service

			PUSH		IY				;save the 24-bit pointer for this specifc transaction

			CALL.IL		Xdos.ADL


;	back here when the flag has been set with IY pointing to the right Fifo variables

		di
			POP		IY				;this transaction's IY pointer off SPL
			LD		BC,(IY +Rx_character_count)


;	console has a character ready for delivery to the user application decrement the character count

ConInReady:		DEC		BC
			LD		(IY +Rx_character_count),BC	;decrement CharCount


;	now retrieve one character from the fifo

ConIn1:			LD		HL,(IY +Rx_buffer_base_address)
			LD		BC,(IY +Rx_out_index)		;get the out index in BC

			ADD		HL,BC				;HL = BufBaseAdr + OutIndex (current ring buffer value)
			INC		BC				;bump the Out pointer

			LD		DE,(IY +Rx_buffer_size_mask)	;the Out pointer always gets masked before saving a bump

			LD		A,C
			AND		A,E				;mask the low byte
			LD		C,A

			LD		A,B
			AND		A,D
			LD		B,A				;masking of all 16 bits is now done
			LD		(IY +Rx_out_index),BC		;store the new counter value in memory

			LD		A,(HL)				;character is returned in A
	ei
			RET.L


;	Interrupt routine to process serial port receive buffer full interrupts

;	Enter:	E = FifoVars index

;	register usage:	HL = BufrBaseAdr, then ring buffer address
;			DE = buffer size mask
;			BC = char counter, then InIndex


;	Step 1:	bump the character count

RxDataReady:		LD		BC,(IY +Rx_character_count)
			LD		DE,(IY +Rx_buffer_size_mask)

			INC		BC				;bump the char count

			LD		A,C
			AND		A,E
			LD		C,A				;mask the low byte

			LD		A,B
			AND		A,D
			LD		B,A				;masking of all 16 bits is now done


;	Step 2:	now test for one past max count		-if it is, then this is the highest we let the count be

			LD		A,C
			OR		A,B
			JR		Z,RBFoverrun			;set Z flag for branch test below

			LD		(IY +Rx_character_count),BC	;store the new char count in memory


;	Step 3:	get the character from the Rx

			LD		BC,(IY +Rx_Data_Register)
			BIT		5,B
			JR		NZ,ItsAnSCCRx

			IN		A,(BC)				;get the received character from the ASC
			JR		$F


ItsAnSCCRx:		IN		A,(BC)				;get the received character from the SCC


;	Step 4:	a place in the buffer is confirmed

$$:			LD		HL,(IY +Rx_buffer_base_address)
			LD		BC,(IY +Rx_in_index)
			ADD		HL,BC
			LD		(HL),A				;put the character into the buffer

			INC		BC				;increment the In index for next time


;	Step 5:	apply the mask to InIndex

			LD		A,C
			AND		A,E
			LD		C,A				;mask the low byte

			LD		A,B
			AND		A,D
			LD		B,A				;masking of all 16 bits is now done

			LD		(IY +Rx_in_index),BC		;store the new value of In in memory

			BIT		7,(IY +Rx_XDOS_Flag_number)
			JP		Z,InterruptQuietExit		;the Flag isn't waiting to be set

			RES		7,(IY +Rx_XDOS_Flag_number)
			LD		A,(IY +Rx_XDOS_Flag_number)
			LD		IYL,A				;DoFlagSet in XDOS expects flag number in IYL
			CALL.IL		DoFlagSet

			JP		DispatchFromInt


RBFoverrun:	jr	$
		LD		BC,(IY +Rx_Data_Register)
			IN		A,(BC)				;get the character from the Rx no matter what
			JP		InterruptQuietExit



;	C O N S O L E	O U T P U T    R O U T I N E S

;	test output of console and printer ports specified in register D
;	not an XIOS entry point    -used by modem communication apps

;	enter:		D = Console #
;	returns:	00 = buffer full		FF = room for one more character

ConOutStatusADL:	LD		E,FIFO_variables_size
			MLT		DE				;multiply the size of the each set of variables by the Console number

			LD		IY,FIFO_variables_table		;24-bit load
			ADD		IY,DE				;calculate the 24-bit address of this channel's fifo variables


;	See if the count = mask. If so, then the char count is at max.

			LD		BC,(IY +Tx_character_count)
			LD		HL,(IY +Tx_buffer_size_mask)
			OR		A,255				;clear Carry and setup for most likely outcome
			SBC		HL,BC
			RET.L		NZ

			SUB		A,A
			RET.L						;count = mask so RETurn with A = 00 and Z = true



;	XIOS Console Output

;	char count always reflects the count that has been sent for processing
;	index pointers are incremented post-operation  -for the next pass

;	register usage:	HL = misc			DE = mask			BC = char count

;	Emter:		D = Console #		C = character

;	Step 1:	compute the base address for the fifo variables for IY


ConsoleOutputADL:	LD		E,FIFO_variables_size		;this 24-bit load takes care of Upper byte for ADD later
			MLT		DE				;multiply the size of the each set of variables by the Console number

			LD		IY,FIFO_variables_table		;24-bit load
			ADD		IY,DE				;calculate the 24-bit address of this channel's fifo variables


;	Step 2:	increment the character count and store it	-test for count = 0 before incrementing the count

			DI
			LD		DE,(IY +Tx_character_count)	;get the character count in DE
			LD		A,E
			OR		A,D
			LD		A,C				;move character to A
			JR		NZ,$F				;Tx buffer is not empty; go insert the character inot the RAM buffer

			BIT		5,(IY +Tx_Data_Register +1)	;test the High Byte of the Tx register to see if this is an SCC
			LD		BC,(IY +Line_Status_Register)	;load BC with the register to check TBE status -UART or SCC
			JR		Z,FoundUART_TX_BuffEmpty	;it's UART0 or UART1

			IN		H,(BC)
			BIT		2,H
			JR		Z,$F				;it isn't empty


;	serial port is an SCC and it is idle at this time. All that is needed is to just put the character into the transmitter

			LD		IXH,IXH
			INC		BC				;move BC to -> the SCC transmit register
			OUT		(BC),A				;send the character now to start the transmitter

			EI
			RET.L						;no need to adjust FIFO data -exit now


;	We found the UART transmitter idle, so put the character in the transmitter and then enable TBE intterupt

FoundUART_TX_BuffEmpty:	LD		BC,(IY +Interrupt_Enable_Register)
			IN		L,(BC)
			SET		1,L
			OUT		(BC),L				;turn on TBE interrupts on the UART and put the chracter in the RAM buffer and EI and exit this interrupt rouine


;	The UART or SCC trasmitter is not empty, so store the character in the circular buffer in RAM

;	Enter:;	DE = character count
;		  A = character

$$:			INC		DE
			LD		(IY+ Tx_character_count),DE	;store the new character count in memory


;	Step 3: add the last stored Index to the buffer base address

			LD		HL,(IY +Tx_buffer_base_address)
			LD		BC,(IY +Tx_in_index)
			ADD		HL,BC
			LD		(HL),A				;put the character into the buffer


;	Step 4:	increment the InIndex		
;		...and the transmitter is currently enabled, so no need to start the transmitter interrupts
;		now increment the In pointer and stash the character into the ring buffer

			LD		HL,(IY +Tx_buffer_size_mask)

			INC		BC				;bump InIndex

			LD		A,C
			AND		A,L
			LD		C,A

			LD		A,B		
			AND		A,H
			LD		B,A				;1masking of all 16 bits is now done
			LD		(IY +Tx_in_index),BC		;store the new index value in memory for next time


;	Step 5:	last thing -see if we hit the count ceiling	-Carry will always be cleared because of previously executed AND

			SBC		HL,DE				;compare the count to the mask which is the same thing as max count
			JR		Z,$F

			EI
			RET.L						;all done


;	no more room at the Inn. Flag Wait this process to give time for the buffer to empty some

$$:			LD		E,(IY +Tx_XDOS_Flag_number)
			SET		7,(IY +Tx_XDOS_Flag_number)	;indicate we're waiting for this flag to clear

			LD		C,132				;Flag Wait
			JP		Xdos.ADL


;	the Mode 2 interrupt vector table entry for the UARTs point here

	external	DispatchFromInt, DispStack, ReadyListRoot.24

UART0intr:		PUSH		IX
			LD		IX,(ReadyListRoot.24)

			LD		(IX+ PD_IY_save),IY		;stash IY
			LD		IY,UART0_FIFO_variables
			JR		UART_ISR_common


UART1intr:		PUSH		IX
			LD		IX,(ReadyListRoot.24)

			LD		(IX+ PD_IY_save),IY
			LD		IY,UART1_FIFO_variables

;	at this point, AF and IX are saved on SPL, IY is saved in the PD. IX -> PD and IY -> fifo variables for this port

;	both CPU interrupt routines execute from here


UART_ISR_common:	LD		(IX +PD_HL_save),HL		;save HL
			POP		HL
			LD		(IX +PD_IX_save),HL		;save IX

			PUSH		AF
			POP		HL
			LD		(IX +PD_AF_save),HL		;save AF

			LD		(IX +PD_DE_save),DE		;stash DE
			LD		(IX +PD_BC_save),BC		;stash BC	;alternate registers will be saved later, if necessary


;	read the UART Interrupt Identification Register

			LD		BC,(IY +Interrupt_Identification_Register)
			IN		A,(BC)


;	vector according to the interrupt source that triggered the interrupt

			LD		DE,%000307			;entry word size in D, mask in E
			RRCA						;Shift right one bit because these bits are in bits 3 ,2 and 1 of the IIR
			AND		E				;mask off everything else
			LD		E,A
			MLT		DE				;multiply by 3 (entries in table are each 3 bytes)
			LD		HL,UARTintrTable
			ADD		HL,DE
			LD		HL,(HL)
			JP		(HL)				;calculate the 24-bit address and jump to it


;	each entry in this vector table for eZ80 UARTs is 3 bytes

UARTintrTable:		dw24		ModemStatus			;000
			dw24		TxBufferEmpty			;001
			dw24		RxDataReady			;010
			dw24		RxLineStatus			;011


RxLineStatus:		LD		BC,(IY +Modem_Status_Register)
			DEC		C				;change to point to the UART Line Status Register
			IN		A,(BC)

			LD		BC,(IY +Rx_Data_Register)	;read in the apparently corrupted character
			IN		A,(BC)				;clear to stop further interrupts
			JP		InterruptQuietExit


;	DTR/CTS flow control interrupt for UART0 and UART1. This is used to respond to the connected ASCII terminal DTR signal that it wants us to pause
;	The connected terminal is connected to our Clear To Send modem signal input

ModemStatus:		LD		BC,(IY +Modem_Status_Register)
			LD		A,UART1_MSR
			CP		A,C
			JR		Z,Uart1_ModemStatus


;	"Console", Uart0 in the Zilog Dev kit board, test CTS bit in UART register

			TSTIO		%10
			JR		ModemStatusCommon


;	"Modem", Uart1 in the Zilog Dev Kit board must use DSR in UART register

Uart1_ModemStatus:	TSTIO		%20				;test if any of the 4 control lines transitioned

ModemStatusCommon:	LD		C,(IY +Interrupt_Enable_Register)
			JR		NZ,TurnTxBackON

			IN		A,(BC)
			RES		1,A
			OUT		(BC),A				;disable transmitter empty interrupts
			JR		InterruptQuietExit


TurnTxBackON:		IN		A,(BC)
			SET		1,A
			OUT		(BC),A				;enable transmitter empty interrupts
			JR		InterruptQuietExit


TxBufferEmpty:		LD		A,(IY +Tx_FIFO_capacity)	;eZ80 UARTs FIFO size is 16, SCCs FIFO size is 4
			LD		(IY +Tx_FIFO_count),A		;reset the Tx FIFO fill counter

			LD		BC,(IY +Tx_character_count)
			LD		A,B
			OR		A,C
			JR		NZ,InsertIntoTxRAMbuffer	;more characters to transmit


;	TBE interrupt happened and the character count is 0, so disable Tx empty interrupts

			LD		BC,(IY +Interrupt_Enable_Register)
;			BIT		6,B				;Memory I/O address
			BIT		5,B				;Detect if this is an SCC
			JR		NZ,TxBufferEmpty_SCC


;	process for on-chip UART

			IN		A,(BC)
			RES		1,A				;disable TBE interrupts because there are no more charcters to transmit at this instant
			OUT		(BC),A
			JR		InterruptQuietExit


TxBufferEmpty_SCC:	DEC		BC
			LD		A,%28				;Reset Tx Int Pending
			OUT		(BC),A
			JR		InterruptQuietExit


InsertIntoTxRAMbuffer:	DEC		BC
			LD		(IY +Tx_character_count),BC


;	now retrieve one character from the FIFO

			LD		HL,(IY +Tx_buffer_base_address)
			LD		DE,(IY +Tx_out_index)
			ADD		HL,DE
			LD		A,(HL)				;get the character into A

			LD		BC,(IY +Tx_Data_Register)
			BIT		5,B				;detect whether UART or SCC
			JR		NZ,TxBufferNotEmpty_SCC

			OUT		(BC),A				;insert the character into the Transmit Holding Buffer of the ASC
			JR		$F


TxBufferNotEmpty_SCC:	OUT		(BC),A				;put the character in the Tx data register of the SCC

$$:			INC		DE				;increment the index pointer by 1


;	now mask the index pointer

			LD		BC,(IY +Tx_buffer_size_mask)
	
			LD		A,E				;DE has OutIndex
			AND		A,C
			LD		E,A

			LD		A,D
			AND		A,B
			LD		D,A

			LD		(IY +Tx_out_index),DE		;Index updated for next time

			LD		A,E
			AND		A,(IY +Tx_buffer_size_mask)
			LD		(IY +Tx_out_index),A		;Index updated for next time
	
			LD		A,D				;DE has OutIndex
			AND		A,(IY +Tx_buffer_size_mask +1)
			LD		(IY +Tx_out_index +1),A		;index updated for next time

			LD		BC,(IY +Tx_character_count)
			LD		A,B
			OR		A,C
			JR		NZ,$F

 
;	uenable below to enable checking for a next bad address that the upcoming RET will vector to

	IF	ValidRETIaddressCheck

			LD		HL,0000
			ADD		HL,SP

			LD		A,02
			CP		A,(HL)
			JR		Z,InterruptQuietExit

			INC		A
			CP		A,(HL)
			JR		Z,InterruptQuietExit

			JR		$
	ENDIF

;	count is now 0, our work is done. The next interrupt will turn off TBE interrupts
;	to reduce Dispatches when a Tx event need not trigger immediate CPU resource for the sending process

InterruptQuietExit:	LD		HL,(IX +PD_AF_save)
			PUSH		HL
			POP		AF				;restore AF
			LD		BC,(IX +PD_BC_save)		;restore BC
			LD		DE,(IX +PD_DE_save)		;restore DE
			LD		HL,(IX +PD_HL_save)		;restore HL
			LD		IY,(IX +PD_IY_save)		;restore IY
			LD		IX,(IX +PD_IX_save)		;restore IX
			EI
			RET.L


;	now check if the char count matches the threshold	CharCount is saved in HL

$$:			LD		HL,(IY +Tx_buffer_threshold)
			SBC		HL,BC				;previous AND cleared Carry for us
			JR		Z,AtTheshold

			DEC		(IY +Tx_FIFO_count)
			JR		NZ,InsertIntoTxRAMbuffer	;if we haven't exceeded 16 if UART or 4 if SCC, so stuff 1 more in the Tx hardware


;	Either the h/w buffer is full or the count matches the threshold. Now check if the flag is set or not.

AtTheshold:		BIT		7,(IY +Tx_XDOS_Flag_number)
			JR		Z,InterruptQuietExit		;not set, we're on the way up filling the buffer

			RES		7,(IY +Tx_XDOS_Flag_number)	;we're on the way down. Now clear it and tell XDOS
			LD		A,(IY +Tx_XDOS_Flag_number)	;put the flag number in E for XDOS

			LD		IYL,A
			CALL.IL		DoFlagSet			;go to Commmon memory in Z80 land to finish

			JP		DispatchFromInt


;	Since the SCC feature Auto Enables implements RTS in a purely accurate way, we can't use that feature and must implement hardware handshake with interrupts
;	SCC DCD pin is connected to DSR of the serial DB9 coonector
;	arrive with IY pointing to the specific SCC channel variables


ExternalStatusChange:	LD		BC,(IY +SCC_Command_Register)
			IN		A,(BC)				;read in RR0 and isolate status of DCD (DSR line of RS-232 DB9 connector)
			BIT		3,A				;test state of just DCD

			LD		A,WR5 | %10			;reset External Status Interrupts and point to RR5 in one operation
			OUT		(BC),A

			LD		A,%E2				;for WR5, disable the transmitter and keep both CTS DSR asserted
			JR		Z,DisableTx			;either or both CTS and DCD (DSR) are set; need to flow off

			LD		A,%EA				;for WR5, re-enable the transmitter and keep both CTS DCD (DSR) asserted

DisableTx:		OUT		(BC),A				;to WR5
			JR		InterruptQuietExit


;	arrive here with IY -> respective SCC Command Register address

SCC_Reset_SRC:		LD		BC,(IY +SCC_Command_Register)
			LD		A,%30
			OUT		(BC),A
			JR		InterruptQuietExit


SCC0intr:		PUSH		IX
			LD		IX,(ReadyListRoot.24)

			LD		(IX+ PD_IY_save),IY		;save IY
			LD		IY,SCC0_B_FIFO_variables
			JR		VectorToSCCisr


SCC1intr:		PUSH		IX
			LD		IX,(ReadyListRoot.24)

			LD		(IX+ PD_IY_save),IY
			LD		IY,SCC1_B_FIFO_variables


;	at this point, AF and IX are saved on SPL, IY is saved in the PD. IX -> PD and IY -> fifo variables for this port
;	both CPU interrupt routines execute from here

VectorToSCCisr:		LD		(IX +PD_HL_save),HL		;save HL
			POP		HL				;pull IX off the stack
			LD		(IX +PD_IX_save),HL		;save IX

			PUSH		AF
			POP		HL
			LD		(IX +PD_AF_save),HL		;save AF
			LD		(IX +PD_DE_save),DE		;stash DE
			LD		(IX +PD_BC_save),BC		;stash BC	alternate registers will be saved later in XDOS

			LD		BC,(IY +SCC_Command_Register)	;at this point,  PD. IX -> PD and IY -> fifo variables for this port
			LD		A,WR2				;setup for a read from RR2 -only channel B has the interrupt vector on each SCC
			OUT		(BC),A

			LD		IXH,IXH				;this delay is required between two sequential read or write SCC accesses,four NOPs won't do it
			IN		A,(BC)				;reading RR2 does a s/w internal interrupt acknowledge cycle on the IC
			CP		A,08				;a value here of 08 or higher means it is SCC Channel A
			JR		C,VectorIsForSCC_B		;branch if already pointing to the correct FIFO variables		

			LEA		IY,IY -FIFO_variables_size	;adjust IY to back up to point to this SCC's Channel A variables

			SUB		A,08				;this trick allows one vector table to be used

VectorIsForSCC_B:	ADD		A,A				;double the byte entries in table from 2 to 4, bit 7 clears CF
			SBC		HL,HL				;zero out HL
			LD		L,A

			LD		DE,SCC_vectors
			ADD		HL,DE
			LD		HL,(HL)
			JP		(HL)


;	each entry for the SCC vector table is 4 bytes. This one vector table is used by all 4 of the on-board SCC channels

SCC_vectors:		dl		TxBufferEmpty			;00 or 08
			dl		ExternalStatusChange		;02 or 0A
			dl		RxDataReady			;04 or 0C
			dl		SCC_Reset_SRC			;06 or 0E
