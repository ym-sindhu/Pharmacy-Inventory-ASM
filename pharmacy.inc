INCLUDE Irvine32.inc            ; Irvine library (.386, .model, .stack)
.686                            ; needed for CMOVcc (Pentium Pro and later)

INCLUDELIB user32.lib           ; needed for GetAsyncKeyState

;---------------------------- Constants ------------------------------
MAX_MEDS      = 50              ; capacity of the inventory array
NAME_LEN      = 20              ; max characters in a medicine name
NUM_CATS      = 5               ; number of categories
CAT_LEN       = 12              ; width of one row in categoryNames
LOW_STOCK     = 10              ; quantity below this = low stock
MAX_QTY       = 5000            ; max units of one medicine
MAX_PRICE     = 5000            ; max price (Rs) of one unit
BULK_QTY      = 10              ; buying >= this many gives a discount
SOON_MONTHS   = 3               ; "expiring soon" window in months
MAX_TRIES     = 3               ; login attempts allowed
PASS_KEY      = 5Ah             ; XOR key used to hide the password

; bit numbers inside Medicine.flags
FLAG_RX       = 0               ; prescription required
FLAG_LOW      = 1               ; low stock
FLAG_EXP      = 2               ; expired
MASK_RX       = 1 SHL FLAG_RX
MASK_LOW      = 1 SHL FLAG_LOW
MASK_EXP      = 1 SHL FLAG_EXP

; sort modes
SORT_BY_NAME  = 1
SORT_BY_QTY   = 2
SORT_BY_ID    = 3

; Conditional assembly switch: set to 1 to skip the login screen
; while testing. Must be 0 in the final build.
SKIP_LOGIN    = 0

;---------------------------- Structures -----------------------------
; Expiry date packed in one WORD:  bits 4..11 = year-2000, bits 0..3 = month
; The UNION lets us read it as one WORD or as two separate bytes.
ExpiryDate UNION
    packed  WORD ?
    parts   BYTE 2 DUP(?)
ExpiryDate ENDS

Medicine STRUCT
    medId     DWORD ?                   ; unique ID (101, 102, ...)
    medName   BYTE NAME_LEN+1 DUP(?)    ; null-terminated name
    category  BYTE ?                    ; 0..NUM_CATS-1
    flags     BYTE ?                    ; status bits (see FLAG_xxx)
    shelf     BYTE ?                    ; shelf number 1..50
    quantity  DWORD ?                   ; units in stock
    price     REAL4 ?                   ; price per unit (Rs)
    expiry    ExpiryDate <>             ; packed expiry month/year
    batchNo   DWORD ?                   ; batch code (LCG generated)
Medicine ENDS

;------------------------------ Macros -------------------------------
; Print a literal string
mPrint MACRO text
    LOCAL msgText
    .data
    msgText BYTE text, 0
    .code
    push edx
    mov  edx, OFFSET msgText
    call WriteString
    pop  edx
ENDM

; Print a literal string followed by a new line
mPrintLn MACRO text
    mPrint text
    call Crlf
ENDM

; Change the text colour (background stays black)
mColor MACRO fore
    push eax
    mov  eax, fore + (black * 16)
    call SetTextColor
    pop  eax
ENDM

;------------------------- Procedure prototypes ----------------------
; utils.asm
ReadNumberInRange PROTO, minVal:DWORD, maxVal:DWORD
ReadNameInput     PROTO, pBuf:PTR BYTE, maxChars:DWORD
ReadYesNo         PROTO
ReadPassword      PROTO, pBuf:PTR BYTE, maxChars:DWORD
MyStrLen          PROTO, pStr:PTR BYTE
ToUpperCopy       PROTO, pSrc:PTR BYTE, pDst:PTR BYTE
CheckDigit           PROTO
StrEqual          PROTO, pStr1:PTR BYTE, pStr2:PTR BYTE
StrContains       PROTO, pHay:PTR BYTE, pNeedle:PTR BYTE
PrintPadded       PROTO, pStr:PTR BYTE, fieldWidth:DWORD
PrintDecPadded    PROTO, numValue:DWORD, fieldWidth:DWORD
PrintSpaces       PROTO, numSpaces:DWORD
PrintMoney        PROTO, pValue:PTR REAL8
PrintExpiry       PROTO, packedDate:DWORD
MoveCursor        PROTO, xPos:DWORD, yPos:DWORD
LcgSeed           PROTO
LcgNext           PROTO
GenerateBatchCode PROTO
ComputeChecksum   PROTO, pData:PTR BYTE, dataBytes:DWORD
GetTodayPacked    PROTO
GetMonthIndex     PROTO, packedDate:DWORD

; inventory.asm
AddMedicine       PROTO
ViewMedicines     PROTO
SearchByName      PROTO
SearchById        PROTO
SellMedicine      PROTO
RestockMedicine   PROTO
DeleteMedicine    PROTO
SortMenu          PROTO
LoadSampleData    PROTO
AddSampleMed      PROTO, pName:PTR BYTE, catIdx:DWORD, qtyVal:DWORD,
                         priceRs:DWORD, expMonth:DWORD, expYear:DWORD, rxFlag:DWORD
GetMedPtr         PROTO, index:DWORD
PrintTableHeader  PROTO
PrintMedicineRow  PROTO, pMed:PTR Medicine
PrintMedicineCard PROTO, pMed:PTR Medicine
ShowCategoryList  PROTO

; reports.asm
UpdateFlags       PROTO, pMed:PTR Medicine
RefreshAllFlags   PROTO
CountAlerts       PROTO
ShowAlerts        PROTO
ShowReports       PROTO

; fileio.asm
SaveInventory     PROTO
LoadInventory     PROTO
SaveFromMenu      PROTO

; Win32 function not declared by Irvine32.
; Conditional assembly: declare it only if Irvine has not done so.
IFNDEF GetAsyncKeyState
    GetAsyncKeyState PROTO, vKey:DWORD
ENDIF
