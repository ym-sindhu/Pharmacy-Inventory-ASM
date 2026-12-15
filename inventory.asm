
INCLUDE pharmacy.inc

PUBLIC medList, medCount, nextId, categoryNames
PUBLIC sessionSales, billCount, unitsSold

; procedures used only inside this module
SortInventory     PROTO, sortMode:DWORD

.data
;---------------- Shared inventory data (array of structures) --------
medList     Medicine MAX_MEDS DUP(<>)
medCount    DWORD 0                 ; records currently stored
nextId      DWORD 101               ; next ID to give out

; 2-D array of strings: NUM_CATS rows x CAT_LEN columns
categoryNames BYTE "Tablet     ", 0
              BYTE "Syrup      ", 0
              BYTE "Injection  ", 0
              BYTE "Capsule    ", 0
              BYTE "Ointment   ", 0

;---------------- Sales figures for this session --------------------
sessionSales REAL8 0.0
billCount    DWORD 0
unitsSold    DWORD 0

;---------------- Working variables ----------------------------------
inputBuf     BYTE 64 DUP(0)
upperKey     BYTE 64 DUP(0)
upperName    BYTE 64 DUP(0)
cmpBufA      BYTE NAME_LEN+1 DUP(0)
cmpBufB      BYTE NAME_LEN+1 DUP(0)
tempInt      DWORD ?
qtySold      DWORD ?
billSubtotal REAL8 ?
billDiscount REAL8 ?
billNet      REAL8 ?
unitPrice    REAL8 ?
discountRate REAL8 0.05             ; 5% bulk discount

; header labels for the table
hdrId    BYTE "ID",0
hdrName  BYTE "Name",0
hdrCat   BYTE "Category",0
hdrQty   BYTE "Qty",0
hdrPrice BYTE "Price",0
hdrExp   BYTE "Expiry",0
hdrRx    BYTE "Rx",0
hdrStat  BYTE "Status",0
txtYes   BYTE "Yes",0
txtNo    BYTE "No",0

; sample data names
smp1 BYTE "Panadol 500mg",0
smp2 BYTE "Augmentin 625mg",0
smp3 BYTE "Brufen Syrup",0
smp4 BYTE "Polyfax",0
smp5 BYTE "Insulin Mixtard 30",0
smp6 BYTE "Omeprazole 20mg",0
smp7 BYTE "Ceftriaxone 1g",0
smp8 BYTE "Risek 40mg",0

.code
;---------------------------------------------------------------------
; GetMedPtr
; Converts a record number into the address of the record.
; Receives: index = record number (0 = first)
; Returns:  EAX = OFFSET medList + index * SIZEOF Medicine
;---------------------------------------------------------------------
GetMedPtr PROC USES edx, index:DWORD
    mov  eax, index
    mov  edx, SIZEOF Medicine
    mul  edx
    add  eax, OFFSET medList
    ret
GetMedPtr ENDP

;---------------------------------------------------------------------
; ShowCategoryList
; Prints the categories from the 2-D string array.
; Receives: nothing
; Returns:  nothing
;---------------------------------------------------------------------
ShowCategoryList PROC USES eax ecx edx esi
    mov  esi, OFFSET categoryNames  ; base address
    mov  ecx, 0                     ; row index
cat_loop:
    mPrint "     "
    mov  eax, ecx
    inc  eax
    call WriteDec
    mPrint ". "
    mov  eax, ecx
    mov  edx, CAT_LEN
    mul  edx                        ; EAX = row * CAT_LEN
    lea  edx, [esi + eax]           ; base + index
    call WriteString
    call Crlf
    inc  ecx
    cmp  ecx, NUM_CATS
    jl   cat_loop
    ret
ShowCategoryList ENDP

;---------------------------------------------------------------------
; PrintTableHeader
; Prints the column titles of the medicine table.
; Receives: nothing
; Returns:  nothing
;---------------------------------------------------------------------
PrintTableHeader PROC
    mColor lightCyan
    mPrint "  "
    INVOKE PrintPadded, ADDR hdrId, 6
    INVOKE PrintPadded, ADDR hdrName, 21
    INVOKE PrintPadded, ADDR hdrCat, 12
    INVOKE PrintPadded, ADDR hdrQty, 7
    INVOKE PrintPadded, ADDR hdrPrice, 8
    INVOKE PrintPadded, ADDR hdrExp, 10
    INVOKE PrintPadded, ADDR hdrRx, 5
    INVOKE PrintPadded, ADDR hdrStat, 7
    call Crlf
    mPrintLn "  ----------------------------------------------------------------------------"
    mColor white
    ret
PrintTableHeader ENDP

;---------------------------------------------------------------------
; PrintMedicineRow
; Prints one medicine as a table row. Colour shows its status.
; Receives: pMed = address of a Medicine record
; Returns:  nothing
;---------------------------------------------------------------------
PrintMedicineRow PROC USES eax ebx edx esi, pMed:PTR Medicine
    mov  esi, pMed
    movzx ebx, (Medicine PTR [esi]).flags

    test ebx, MASK_EXP
    jz   check_low
    mColor lightRed
    jmp  print_cols
check_low:
    test ebx, MASK_LOW
    jz   normal_row
    mColor yellow
    jmp  print_cols
normal_row:
    mColor white

print_cols:
    mPrint "  "
    mov  eax, (Medicine PTR [esi]).medId
    INVOKE PrintDecPadded, eax, 6
    lea  edx, (Medicine PTR [esi]).medName
    INVOKE PrintPadded, edx, 21

    movzx eax, (Medicine PTR [esi]).category
    mov  edx, CAT_LEN
    mul  edx
    add  eax, OFFSET categoryNames  ; row address in 2-D array
    INVOKE PrintPadded, eax, 12

    mov  eax, (Medicine PTR [esi]).quantity
    INVOKE PrintDecPadded, eax, 7

    fld  (Medicine PTR [esi]).price
    fistp tempInt
    INVOKE PrintDecPadded, tempInt, 8

    movzx eax, (Medicine PTR [esi]).expiry.packed
    INVOKE PrintExpiry, eax
    INVOKE PrintSpaces, 3

    bt   ebx, FLAG_RX               ; Carry = prescription bit
    jnc  rx_no
    INVOKE PrintPadded, ADDR txtYes, 5
    jmp  rx_done
rx_no:
    INVOKE PrintPadded, ADDR txtNo, 5
rx_done:
    test ebx, MASK_EXP
    jz   status_low
    mPrint "EXPIRED"
    jmp  row_end
status_low:
    test ebx, MASK_LOW
    jz   status_ok
    mPrint "LOW"
    jmp  row_end
status_ok:
    mPrint "OK"
row_end:
    call Crlf
    mColor white
    ret
PrintMedicineRow ENDP

;---------------------------------------------------------------------
; PrintMedicineCard
; Prints every field of one medicine (detail view).
; Receives: pMed = address of a Medicine record
; Returns:  nothing
;---------------------------------------------------------------------
PrintMedicineCard PROC USES eax ebx edx esi, pMed:PTR Medicine
    mov  esi, pMed
    movzx ebx, (Medicine PTR [esi]).flags
    mColor lightCyan
    mPrintLn "  ------------------- Medicine Details -------------------"
    mColor white
    mPrint "   ID            : "
    mov  eax, (Medicine PTR [esi]).medId
    call WriteDec
    call Crlf
    mPrint "   Name          : "
    lea  edx, (Medicine PTR [esi]).medName
    call WriteString
    call Crlf
    mPrint "   Category      : "
    movzx eax, (Medicine PTR [esi]).category
    mov  edx, CAT_LEN
    mul  edx
    lea  edx, categoryNames[eax]
    call WriteString
    call Crlf
    mPrint "   Quantity      : "
    mov  eax, (Medicine PTR [esi]).quantity
    call WriteDec
    mPrintLn " units"
    mPrint "   Unit Price    : "
    fld  (Medicine PTR [esi]).price
    fstp unitPrice
    INVOKE PrintMoney, ADDR unitPrice
    call Crlf
    mPrint "   Expiry        : "
    movzx eax, (Medicine PTR [esi]).expiry.packed
    INVOKE PrintExpiry, eax
    call Crlf
    mPrint "   Prescription  : "
    bt   ebx, FLAG_RX
    jnc  card_no_rx
    mPrintLn "Required"
    jmp  card_shelf
card_no_rx:
    mPrintLn "Not required"
card_shelf:
    mPrint "   Shelf No.     : "
    movzx eax, (Medicine PTR [esi]).shelf
    call WriteDec
    call Crlf
    mPrint "   Batch Code    : "
    mov  eax, (Medicine PTR [esi]).batchNo
    call WriteHex
    call Crlf
    mPrint "   Status        : "
    test ebx, MASK_EXP
    jz   card_low
    mColor lightRed
    mPrintLn "EXPIRED - do not sell"
    jmp  card_end
card_low:
    test ebx, MASK_LOW
    jz   card_ok
    mColor yellow
    mPrintLn "LOW STOCK - reorder soon"
    jmp  card_end
card_ok:
    mColor lightGreen
    mPrintLn "OK"
card_end:
    mColor white
    mPrintLn "  --------------------------------------------------------"
    ret
PrintMedicineCard ENDP

;---------------------------------------------------------------------
; FindIndexById
; Linear search on medId.
; Receives: idToFind = ID to search
; Returns:  EAX = index, or -1 if not found
;---------------------------------------------------------------------
FindIndexById PROC USES ecx edx esi, idToFind:DWORD
    mov  ecx, medCount
    mov  esi, OFFSET medList
    mov  edx, idToFind
    xor  eax, eax
    jecxz id_not_found
id_loop:
    cmp  (Medicine PTR [esi]).medId, edx
    je   id_found
    add  esi, SIZEOF Medicine
    inc  eax
    loop id_loop
id_not_found:
    mov  eax, -1
id_found:
    ret
FindIndexById ENDP

;---------------------------------------------------------------------
; AskForMedicine
; Asks the user for an ID and finds the record.
; Receives: nothing
; Returns:  EAX = address of the record, or 0 if not found
;---------------------------------------------------------------------
AskForMedicine PROC
    mPrint "  Enter Medicine ID: "
    INVOKE ReadNumberInRange, 1, 999999
    INVOKE FindIndexById, eax
    cmp  eax, -1
    jne  ask_found
    mColor lightRed
    mPrintLn "  No medicine with this ID."
    mColor white
    mov  eax, 0
    ret
ask_found:
    INVOKE GetMedPtr, eax
    ret
AskForMedicine ENDP

;---------------------------------------------------------------------
; IsDuplicateName
; Case-insensitive check whether a name already exists.
; Receives: pName = address of the new name
; Returns:  CF = 1 if the name exists, CF = 0 otherwise
;---------------------------------------------------------------------
IsDuplicateName PROC USES eax ecx esi, pName:PTR BYTE
    INVOKE ToUpperCopy, pName, ADDR cmpBufA
    mov  ecx, medCount
    mov  esi, OFFSET medList
    jecxz dup_none
dup_loop:
    push ecx
    lea  eax, (Medicine PTR [esi]).medName
    INVOKE ToUpperCopy, eax, ADDR cmpBufB
    INVOKE StrEqual, ADDR cmpBufA, ADDR cmpBufB
    pop  ecx                        ; POP does not change the flags
    jc   dup_found                  ; CF = 1 -> same name
    add  esi, SIZEOF Medicine
    loop dup_loop
dup_none:
    clc                             ; CF = 0 -> not a duplicate
    ret
dup_found:
    stc                             ; CF = 1 -> duplicate
    ret
IsDuplicateName ENDP

;---------------------------------------------------------------------
; AddMedicine
; Menu option 1: adds a new medicine with full input validation.
; Receives: nothing
; Returns:  nothing
;---------------------------------------------------------------------
AddMedicine PROC USES eax ebx ecx edx esi edi
    LOCAL expMonth:DWORD, nameLen:DWORD

    mColor lightGreen
    mPrintLn "  ===================== ADD NEW MEDICINE ====================="
    mColor white
    cmp  medCount, MAX_MEDS
    jl   has_space
    mColor lightRed
    mPrintLn "  Inventory is full! Delete a record first."
    mColor white
    ret

has_space:
    INVOKE GetMedPtr, medCount
    mov  esi, eax                   ; ESI -> empty slot

    ; clear the slot with REP STOSB
    mov  edi, esi
    mov  ecx, SIZEOF Medicine
    xor  al, al
    cld
    rep  stosb

    ; ---- name (not empty, not duplicate, max NAME_LEN chars) ----
ask_name:
    mPrint "  Medicine name (max 20 characters): "
    INVOKE ReadNameInput, ADDR inputBuf, NAME_LEN+1
    cmp  eax, NAME_LEN
    jle  len_ok
    mov  eax, NAME_LEN              ; cut extra characters
    mov  inputBuf[NAME_LEN], 0
len_ok:
    mov  nameLen, eax
    INVOKE IsDuplicateName, ADDR inputBuf
    jnc  name_ok                    ; CF = 0 -> name is new
    mColor lightRed
    mPrintLn "  A medicine with this name already exists."
    mColor white
    jmp  ask_name
name_ok:
    lea  edi, (Medicine PTR [esi]).medName
    push esi
    mov  esi, OFFSET inputBuf
    mov  ecx, nameLen
    rep  movsb                      ; copy name (null already there)
    pop  esi

    ; ---- category ----
    mPrintLn "  Categories:"
    INVOKE ShowCategoryList
    mPrint "  Choose category (1-5): "
    INVOKE ReadNumberInRange, 1, NUM_CATS
    dec  eax
    mov  (Medicine PTR [esi]).category, al

    ; ---- quantity ----
    mPrint "  Quantity in stock (0-5000): "
    INVOKE ReadNumberInRange, 0, MAX_QTY
    mov  (Medicine PTR [esi]).quantity, eax

    ; ---- price (stored as REAL4) ----
    mPrint "  Price per unit in Rs (1-5000): "
    INVOKE ReadNumberInRange, 1, MAX_PRICE
    mov  tempInt, eax
    fild tempInt
    fstp (Medicine PTR [esi]).price

    ; ---- expiry date packed into one WORD ----
    mPrint "  Expiry month (1-12): "
    INVOKE ReadNumberInRange, 1, 12
    mov  expMonth, eax
    mPrint "  Expiry year (2020-2099): "
    INVOKE ReadNumberInRange, 2020, 2099
    sub  eax, 2000
    shl  eax, 4                     ; year into bits 4..11
    or   eax, expMonth              ; month into bits 0..3
    mov  (Medicine PTR [esi]).expiry.packed, ax

    ; ---- prescription flag ----
    mPrint "  Prescription required? (Y/N): "
    INVOKE ReadYesNo
    movzx ebx, (Medicine PTR [esi]).flags
    cmp  eax, 1
    jne  no_rx
    bts  ebx, FLAG_RX               ; set the Rx bit
no_rx:
    mov  (Medicine PTR [esi]).flags, bl

    ; ---- shelf (Irvine RandomRange) and batch code (our LCG) ----
    mov  eax, 50
    call RandomRange                ; 0..49
    inc  eax
    mov  (Medicine PTR [esi]).shelf, al
    INVOKE GenerateBatchCode
    mov  (Medicine PTR [esi]).batchNo, eax

    ; ---- ID ----
    mov  eax, nextId
    mov  (Medicine PTR [esi]).medId, eax
    inc  nextId
    inc  medCount
    INVOKE UpdateFlags, esi

    call Crlf
    mColor lightGreen
    mPrint "  Medicine added successfully! ID = "
    mov  eax, (Medicine PTR [esi]).medId
    call WriteDec
    call Crlf
    mColor white
    INVOKE PrintMedicineCard, esi
    ret
AddMedicine ENDP

;---------------------------------------------------------------------
; AddSampleMed
; Adds one record without asking the user (sample data).
; Receives: pName, catIdx, qtyVal, priceRs, expMonth, expYear, rxFlag
; Returns:  nothing
;---------------------------------------------------------------------
AddSampleMed PROC USES eax ebx ecx esi edi,
        pName:PTR BYTE, catIdx:DWORD, qtyVal:DWORD,
        priceRs:DWORD, expMonth:DWORD, expYear:DWORD, rxFlag:DWORD
    cmp  medCount, MAX_MEDS
    jge  sample_done
    INVOKE GetMedPtr, medCount
    mov  ebx, eax
    mov  edi, ebx
    mov  ecx, SIZEOF Medicine
    xor  al, al
    cld
    rep  stosb                      ; clear record

    lea  edi, (Medicine PTR [ebx]).medName
    mov  esi, pName
copy_sample:
    lodsb
    stosb
    cmp  al, 0
    jne  copy_sample

    mov  eax, catIdx
    mov  (Medicine PTR [ebx]).category, al
    mov  eax, qtyVal
    mov  (Medicine PTR [ebx]).quantity, eax
    fild priceRs
    fstp (Medicine PTR [ebx]).price
    mov  eax, expYear
    sub  eax, 2000
    shl  eax, 4
    or   eax, expMonth
    mov  (Medicine PTR [ebx]).expiry.packed, ax
    mov  eax, rxFlag
    shl  eax, FLAG_RX
    mov  (Medicine PTR [ebx]).flags, al
    mov  eax, 50
    call RandomRange
    inc  eax
    mov  (Medicine PTR [ebx]).shelf, al
    INVOKE GenerateBatchCode
    mov  (Medicine PTR [ebx]).batchNo, eax
    mov  eax, nextId
    mov  (Medicine PTR [ebx]).medId, eax
    inc  nextId
    inc  medCount
    INVOKE UpdateFlags, ebx
sample_done:
    ret
AddSampleMed ENDP

;---------------------------------------------------------------------
; LoadSampleData
; Fills the inventory with 8 test records.
; Receives: nothing
; Returns:  nothing
;---------------------------------------------------------------------
LoadSampleData PROC
    INVOKE AddSampleMed, ADDR smp1, 0, 250,    3,  6, 2028, 0
    INVOKE AddSampleMed, ADDR smp2, 0,  40,   45,  3, 2027, 1
    INVOKE AddSampleMed, ADDR smp3, 1,   8,  180,  1, 2027, 0
    INVOKE AddSampleMed, ADDR smp4, 4,  25,  220, 10, 2026, 0
    INVOKE AddSampleMed, ADDR smp5, 2,   6, 1450,  2, 2027, 1
    INVOKE AddSampleMed, ADDR smp6, 3, 120,   12, 11, 2028, 0
    INVOKE AddSampleMed, ADDR smp7, 2,  30,  350,  8, 2027, 1
    INVOKE AddSampleMed, ADDR smp8, 3,  60,   28,  5, 2028, 0
    ret
LoadSampleData ENDP

;---------------------------------------------------------------------
; ViewMedicines
; Menu option 2: shows the whole inventory as a table.
; Receives: nothing
; Returns:  nothing
;---------------------------------------------------------------------
ViewMedicines PROC USES eax ecx esi
    mColor lightGreen
    mPrintLn "  ======================== ALL MEDICINES ========================"
    mColor white
    mov  ecx, medCount
    jecxz view_empty
    INVOKE RefreshAllFlags
    INVOKE PrintTableHeader
    mov  esi, OFFSET medList
view_loop:
    INVOKE PrintMedicineRow, esi
    add  esi, SIZEOF Medicine
    loop view_loop
    call Crlf
    mPrint "  Total records: "
    mov  eax, medCount
    call WriteDec
    call Crlf
    mColor yellow
    mPrint "  Yellow = low stock   "
    mColor lightRed
    mPrintLn "Red = expired"
    mColor white
    ret
view_empty:
    mPrintLn "  The inventory is empty."
    ret
ViewMedicines ENDP

;---------------------------------------------------------------------
; SearchByName
; Menu option 3: case-insensitive search on part of the name.
; Receives: nothing
; Returns:  nothing
;---------------------------------------------------------------------
SearchByName PROC USES eax ecx edx esi
    LOCAL matches:DWORD
    mColor lightGreen
    mPrintLn "  ===================== SEARCH BY NAME ====================="
    mColor white
    cmp  medCount, 0
    jne  search_start
    mPrintLn "  The inventory is empty."
    ret
search_start:
    mPrint "  Enter full or part of the name: "
    INVOKE ReadNameInput, ADDR inputBuf, NAME_LEN+1
    INVOKE ToUpperCopy, ADDR inputBuf, ADDR upperKey
    INVOKE RefreshAllFlags
    mov  matches, 0
    mov  ecx, medCount
    mov  esi, OFFSET medList
search_loop:
    push ecx
    lea  edx, (Medicine PTR [esi]).medName
    INVOKE ToUpperCopy, edx, ADDR upperName
    INVOKE StrContains, ADDR upperName, ADDR upperKey
    jnc  next_record                ; CF = 0 -> no match
    cmp  matches, 0
    jne  print_match
    INVOKE PrintTableHeader         ; header before first match
print_match:
    INVOKE PrintMedicineRow, esi
    inc  matches
next_record:
    add  esi, SIZEOF Medicine
    pop  ecx
    dec  ecx
    jnz  search_loop

    call Crlf
    cmp  matches, 0
    jne  show_count
    mColor lightRed
    mPrintLn "  No medicine matched your search."
    mColor white
    ret
show_count:
    mPrint "  Matches found: "
    mov  eax, matches
    call WriteDec
    call Crlf
    ret
SearchByName ENDP

;---------------------------------------------------------------------
; BinarySearchRec
; Recursive binary search (divide and conquer) on medId.
; Stack frame made with ENTER / LEAVE
; (ENTER 4,0 = push ebp / mov ebp,esp / sub esp,4).
; Local variable: [ebp-4] = middle
; Receives: on the stack: [ebp+8] = key, [ebp+12] = first, [ebp+16] = last
; Returns:  EAX = index, or -1 if not found
;---------------------------------------------------------------------
BinarySearchRec PROC
    enter 4, 0
    push ebx
    push edx

    mov  eax, [ebp+12]              ; first
    cmp  eax, [ebp+16]              ; first > last ?  -> not found
    jg   bs_not_found
    add  eax, [ebp+16]
    shr  eax, 1                     ; middle = (first + last) / 2
    mov  [ebp-4], eax

    mov  ebx, SIZEOF Medicine
    mul  ebx
    add  eax, OFFSET medList
    mov  ebx, (Medicine PTR [eax]).medId
    cmp  ebx, [ebp+8]
    je   bs_found
    jl   bs_right                   ; middle ID < key -> right half

    ; search left half: last = middle - 1
    mov  eax, [ebp-4]
    dec  eax
    push eax                        ; last
    push DWORD PTR [ebp+12]         ; first
    push DWORD PTR [ebp+8]          ; key
    call BinarySearchRec
    jmp  bs_done

bs_right:                           ; first = middle + 1
    mov  eax, [ebp-4]
    inc  eax
    push DWORD PTR [ebp+16]         ; last
    push eax                        ; first
    push DWORD PTR [ebp+8]          ; key
    call BinarySearchRec
    jmp  bs_done

bs_found:
    mov  eax, [ebp-4]
    jmp  bs_done
bs_not_found:
    mov  eax, -1
bs_done:
    pop  edx
    pop  ebx
    leave
    ret  12
BinarySearchRec ENDP

;---------------------------------------------------------------------
; SearchById
; Menu option 4: sorts by ID, then uses the recursive binary search.
; Receives: nothing
; Returns:  nothing
;---------------------------------------------------------------------
SearchById PROC USES eax ebx esi
    mColor lightGreen
    mPrintLn "  ===================== SEARCH BY ID ====================="
    mColor white
    cmp  medCount, 0
    jne  id_start
    mPrintLn "  The inventory is empty."
    ret
id_start:
    INVOKE SortInventory, SORT_BY_ID    ; binary search needs sorted data
    mPrint "  Enter Medicine ID: "
    INVOKE ReadNumberInRange, 1, 999999
    mov  ebx, medCount
    dec  ebx
    push ebx                        ; last  = count-1
    push 0                          ; first = 0
    push eax                        ; key
    call BinarySearchRec
    cmp  eax, -1
    jne  id_show
    mColor lightRed
    mPrintLn "  No medicine with this ID."
    mColor white
    ret
id_show:
    INVOKE GetMedPtr, eax
    mov  esi, eax
    INVOKE UpdateFlags, esi
    INVOKE PrintMedicineCard, esi
    ret
SearchById ENDP

;---------------------------------------------------------------------
; SellMedicine
; Menu option 5: sells a medicine and prints a bill (FPU).
; Receives: nothing
; Returns:  nothing
;---------------------------------------------------------------------
SellMedicine PROC USES eax ebx esi
    mColor lightGreen
    mPrintLn "  ===================== SELL MEDICINE ====================="
    mColor white
    INVOKE AskForMedicine
    cmp  eax, 0
    jne  sell_found
    ret
sell_found:
    mov  esi, eax
    INVOKE UpdateFlags, esi
    INVOKE PrintMedicineCard, esi
    movzx ebx, (Medicine PTR [esi]).flags

    test ebx, MASK_EXP
    jz   not_expired
    mColor lightRed
    mPrintLn "  This medicine is EXPIRED and cannot be sold."
    mColor white
    ret
not_expired:
    mov  eax, (Medicine PTR [esi]).quantity
    cmp  eax, 0
    jne  in_stock
    mColor lightRed
    mPrintLn "  Out of stock."
    mColor white
    ret
in_stock:
    mPrint "  Quantity to sell (1-"
    call WriteDec
    mPrint "): "
    INVOKE ReadNumberInRange, 1, eax
    mov  qtySold, eax

    bt   ebx, FLAG_RX
    jnc  make_bill
    mColor yellow
    mPrint "  Prescription medicine! Has the customer shown a valid prescription? (Y/N): "
    mColor white
    INVOKE ReadYesNo
    cmp  eax, 1
    je   make_bill
    mColor lightRed
    mPrintLn "  Sale cancelled - prescription required."
    mColor white
    ret

make_bill:
    ; subtotal = price * quantity
    fld  (Medicine PTR [esi]).price
    fst  unitPrice
    fild qtySold
    fmul                            ; ST0 = price * qty
    fstp billSubtotal

    ; discount = subtotal * 5%  (only if qty >= BULK_QTY)
    fldz
    fstp billDiscount
    cmp  qtySold, BULK_QTY
    jl   no_discount
    fld  billSubtotal
    fmul discountRate
    fstp billDiscount
no_discount:
    ; net = subtotal - discount
    fld  billSubtotal
    fsub billDiscount
    fstp billNet

    ; sessionSales = sessionSales + net
    fld  sessionSales
    fadd billNet
    fstp sessionSales

    ; update stock and counters
    mov  eax, qtySold
    sub  (Medicine PTR [esi]).quantity, eax
    add  unitsSold, eax
    inc  billCount
    INVOKE UpdateFlags, esi

    ; ---- print the bill ----
    call Crlf
    mColor lightCyan
    mPrintLn "  ==========================================="
    mPrintLn "            CITY PHARMACY - SALE BILL"
    mPrintLn "  ==========================================="
    mColor white
    mPrint "   Bill No.     : "
    mov  eax, billCount
    call WriteDec
    call Crlf
    mPrint "   Medicine     : "
    lea  edx, (Medicine PTR [esi]).medName
    call WriteString
    call Crlf
    mPrint "   Unit Price   : "
    INVOKE PrintMoney, ADDR unitPrice
    call Crlf
    mPrint "   Quantity     : "
    mov  eax, qtySold
    call WriteDec
    call Crlf
    mPrint "   Subtotal     : "
    INVOKE PrintMoney, ADDR billSubtotal
    call Crlf
    mPrint "   Discount (5%): "
    INVOKE PrintMoney, ADDR billDiscount
    call Crlf
    mPrintLn "  -------------------------------------------"
    mColor lightGreen
    mPrint "   NET TOTAL    : "
    INVOKE PrintMoney, ADDR billNet
    call Crlf
    mColor lightCyan
    mPrintLn "  ==========================================="
    mColor white
    mPrint "   Remaining stock: "
    mov  eax, (Medicine PTR [esi]).quantity
    call WriteDec
    call Crlf

    movzx ebx, (Medicine PTR [esi]).flags
    test ebx, MASK_LOW
    jz   sell_end
    mColor yellow
    mPrintLn "   Warning: stock is now LOW. Please restock."
    mColor white
sell_end:
    ret
SellMedicine ENDP

;---------------------------------------------------------------------
; RestockMedicine
; Menu option 6: adds units, optionally a new batch and expiry.
; Receives: nothing
; Returns:  nothing
;---------------------------------------------------------------------
RestockMedicine PROC USES eax ebx esi
    LOCAL expMonth:DWORD
    mColor lightGreen
    mPrintLn "  ===================== RESTOCK MEDICINE ====================="
    mColor white
    INVOKE AskForMedicine
    cmp  eax, 0
    jne  restock_found
    ret
restock_found:
    mov  esi, eax
    INVOKE UpdateFlags, esi
    INVOKE PrintMedicineCard, esi
    mov  ebx, MAX_QTY
    sub  ebx, (Medicine PTR [esi]).quantity   ; room left
    cmp  ebx, 0
    jg   room_ok
    mPrintLn "  Stock is already at the maximum (5000)."
    ret
room_ok:
    mPrint "  Units to add (1-"
    mov  eax, ebx
    call WriteDec
    mPrint "): "
    INVOKE ReadNumberInRange, 1, ebx
    add  (Medicine PTR [esi]).quantity, eax

    mPrint "  Is this a new batch with a new expiry date? (Y/N): "
    INVOKE ReadYesNo
    cmp  eax, 1
    jne  restock_done
    mPrint "  New expiry month (1-12): "
    INVOKE ReadNumberInRange, 1, 12
    mov  expMonth, eax
    mPrint "  New expiry year (2020-2099): "
    INVOKE ReadNumberInRange, 2020, 2099
    sub  eax, 2000
    shl  eax, 4
    or   eax, expMonth
    mov  (Medicine PTR [esi]).expiry.packed, ax
    INVOKE GenerateBatchCode
    mov  (Medicine PTR [esi]).batchNo, eax
restock_done:
    INVOKE UpdateFlags, esi
    mColor lightGreen
    mPrint "  Stock updated. New quantity: "
    mov  eax, (Medicine PTR [esi]).quantity
    call WriteDec
    call Crlf
    mColor white
    ret
RestockMedicine ENDP

;---------------------------------------------------------------------
; DeleteMedicine
; Menu option 7: deletes a record and shifts the rest up (REP MOVSB).
; Receives: nothing
; Returns:  nothing
;---------------------------------------------------------------------
DeleteMedicine PROC USES eax ebx ecx edx esi edi
    mColor lightGreen
    mPrintLn "  ===================== DELETE MEDICINE ====================="
    mColor white
    mPrint "  Enter Medicine ID: "
    INVOKE ReadNumberInRange, 1, 999999
    INVOKE FindIndexById, eax
    cmp  eax, -1
    jne  del_found
    mColor lightRed
    mPrintLn "  No medicine with this ID."
    mColor white
    ret
del_found:
    mov  ebx, eax                   ; EBX = index to delete
    INVOKE GetMedPtr, ebx
    mov  edi, eax                   ; EDI -> record to delete
    INVOKE PrintMedicineCard, edi
    mColor yellow
    mPrint "  Are you sure you want to delete it? (Y/N): "
    mColor white
    INVOKE ReadYesNo
    cmp  eax, 1
    je   do_delete
    mPrintLn "  Delete cancelled."
    ret
do_delete:
    ; bytes to move = (medCount - index - 1) * SIZEOF Medicine
    mov  eax, medCount
    sub  eax, ebx
    dec  eax
    mov  ecx, SIZEOF Medicine
    mul  ecx
    mov  ecx, eax
    lea  esi, [edi + SIZEOF Medicine]   ; next record
    cld
    rep  movsb                      ; shift following records up
    dec  medCount
    mColor lightGreen
    mPrintLn "  Medicine deleted successfully."
    mColor white
    ret
DeleteMedicine ENDP

;---------------------------------------------------------------------
; CompareMeds
; Compares two records for the bubble sort.
; Receives: pA, pB = two records, sortMode = SORT_BY_NAME / QTY / ID
; Returns:  EAX = 1 if A must come after B, else 0
;---------------------------------------------------------------------
CompareMeds PROC USES ebx esi edi, pA:PTR Medicine, pB:PTR Medicine,
        sortMode:DWORD
    mov  esi, pA
    mov  edi, pB
    cmp  sortMode, SORT_BY_NAME
    jne  cmp_qty

    ; compare names (upper case copies) with CMPSB
    lea  eax, (Medicine PTR [esi]).medName
    INVOKE ToUpperCopy, eax, ADDR cmpBufA
    lea  eax, (Medicine PTR [edi]).medName
    INVOKE ToUpperCopy, eax, ADDR cmpBufB
    mov  esi, OFFSET cmpBufA
    mov  edi, OFFSET cmpBufB
    cld
cmp_next_char:
    mov  bl, [esi]
    cmpsb
    jne  names_differ
    test bl, bl                     ; both strings ended?
    jnz  cmp_next_char
    mov  eax, 0                     ; equal names
    ret
names_differ:
    seta al                         ; A > B -> swap
    movzx eax, al
    ret

cmp_qty:
    cmp  sortMode, SORT_BY_QTY
    jne  cmp_id
    mov  ebx, (Medicine PTR [esi]).quantity
    cmp  ebx, (Medicine PTR [edi]).quantity
    jmp  cmp_result
cmp_id:
    mov  ebx, (Medicine PTR [esi]).medId
    cmp  ebx, (Medicine PTR [edi]).medId
cmp_result:
    setg al
    movzx eax, al
    ret
CompareMeds ENDP

;---------------------------------------------------------------------
; SwapMeds
; Swaps two records byte by byte using XCHG.
; Receives: pA, pB = two records
; Returns:  nothing
;---------------------------------------------------------------------
SwapMeds PROC USES eax ecx esi edi, pA:PTR Medicine, pB:PTR Medicine
    mov  esi, pA
    mov  edi, pB
    mov  ecx, SIZEOF Medicine
swap_loop:
    mov  al, [esi]
    xchg al, [edi]
    mov  [esi], al
    inc  esi
    inc  edi
    loop swap_loop
    ret
SwapMeds ENDP

;---------------------------------------------------------------------
; SortInventory
; Bubble sort of the array of structures.
; Receives: sortMode = SORT_BY_NAME / QTY / ID
; Returns:  nothing
;---------------------------------------------------------------------
SortInventory PROC USES eax ecx esi edi, sortMode:DWORD
    mov  ecx, medCount
    cmp  ecx, 1
    jle  sort_done
    dec  ecx                        ; number of passes
outer_loop:
    push ecx
    mov  esi, OFFSET medList
inner_loop:
    lea  edi, [esi + SIZEOF Medicine]
    INVOKE CompareMeds, esi, edi, sortMode
    cmp  eax, 0
    je   no_swap
    INVOKE SwapMeds, esi, edi
no_swap:
    add  esi, SIZEOF Medicine
    dec  ecx
    jnz  inner_loop
    pop  ecx
    dec  ecx
    jnz  outer_loop
sort_done:
    ret
SortInventory ENDP

;---------------------------------------------------------------------
; SortMenu
; Menu option 8: asks for the sort order, sorts and shows the table.
; Receives: nothing
; Returns:  nothing
;---------------------------------------------------------------------
SortMenu PROC USES eax
    mColor lightGreen
    mPrintLn "  ===================== SORT INVENTORY ====================="
    mColor white
    cmp  medCount, 0
    jne  sort_ask
    mPrintLn "  The inventory is empty."
    ret
sort_ask:
    mPrintLn "     1. By name (A - Z)"
    mPrintLn "     2. By quantity (lowest first)"
    mPrintLn "     3. By ID"
    mPrint "  Choice: "
    INVOKE ReadNumberInRange, 1, 3
    INVOKE SortInventory, eax
    mColor lightGreen
    mPrintLn "  Inventory sorted."
    mColor white
    call Crlf
    INVOKE ViewMedicines
    ret
SortMenu ENDP

END
