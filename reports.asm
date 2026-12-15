
INCLUDE pharmacy.inc

; shared data defined (PUBLIC) in inventory.asm
EXTERN medList:BYTE, medCount:DWORD, categoryNames:BYTE
EXTERN sessionSales:REAL8, billCount:DWORD, unitsSold:DWORD

.data
; 2-D array of numbers: NUM_CATS rows x 2 columns
;   column 0 = number of medicines, column 1 = total units
catStats    DWORD NUM_CATS * 2 DUP(0)
ROW_BYTES   = 2 * TYPE DWORD        ; size of one row (8 bytes)

invValue    REAL8 0.0               ; total value of the stock
totalUnits  DWORD 0
todayIndex  DWORD 0

.code
;---------------------------------------------------------------------
; UpdateFlags
; Recalculates the LOW and EXPIRED bits of one medicine.
; Receives: pMed = address of a Medicine record
; Returns:  nothing (flags field is updated)
;---------------------------------------------------------------------
UpdateFlags PROC USES eax ebx edx esi, pMed:PTR Medicine
    mov  esi, pMed
    movzx ebx, (Medicine PTR [esi]).flags
    and  ebx, NOT (MASK_LOW OR MASK_EXP)    ; clear old status bits

    ; LOW bit: SETcc gives 1 if quantity < LOW_STOCK
    xor  eax, eax
    cmp  (Medicine PTR [esi]).quantity, LOW_STOCK
    setl al
    shl  eax, FLAG_LOW
    or   ebx, eax

    ; EXPIRED bit: expiry month earlier than the current month
    INVOKE GetTodayPacked
    movzx edx, (Medicine PTR [esi]).expiry.packed
    cmp  edx, eax
    jge  not_expired
    bts  ebx, FLAG_EXP
not_expired:
    mov  (Medicine PTR [esi]).flags, bl
    ret
UpdateFlags ENDP

;---------------------------------------------------------------------
; RefreshAllFlags
; Updates the status bits of every record.
; Receives: nothing
; Returns:  nothing
;---------------------------------------------------------------------
RefreshAllFlags PROC USES ecx esi
    mov  ecx, medCount
    jecxz refresh_done
    mov  esi, OFFSET medList
refresh_loop:
    INVOKE UpdateFlags, esi
    add  esi, SIZEOF Medicine
    loop refresh_loop
refresh_done:
    ret
RefreshAllFlags ENDP

;---------------------------------------------------------------------
; CountAlerts
; Counts low-stock and expired medicines.
; Receives: nothing
; Returns:  EAX = low-stock count, EDX = expired count
;---------------------------------------------------------------------
CountAlerts PROC USES ecx esi
    INVOKE RefreshAllFlags
    xor  eax, eax
    xor  edx, edx
    mov  ecx, medCount
    jecxz count_done
    mov  esi, OFFSET medList
count_loop:
    test (Medicine PTR [esi]).flags, MASK_LOW
    jz   count_exp
    inc  eax
count_exp:
    test (Medicine PTR [esi]).flags, MASK_EXP
    jz   count_next
    inc  edx
count_next:
    add  esi, SIZEOF Medicine
    loop count_loop
count_done:
    ret
CountAlerts ENDP

;---------------------------------------------------------------------
; ShowAlerts
; Menu option 9: lists expired, expiring-soon and low-stock items.
; Receives: nothing
; Returns:  nothing
;---------------------------------------------------------------------
ShowAlerts PROC USES eax ebx ecx edx esi
    LOCAL found:DWORD
    mColor lightGreen
    mPrintLn "  ===================== STOCK & EXPIRY ALERTS ====================="
    mColor white
    cmp  medCount, 0
    jne  alerts_start
    mPrintLn "  The inventory is empty."
    ret
alerts_start:
    INVOKE RefreshAllFlags
    INVOKE GetTodayPacked
    INVOKE GetMonthIndex, eax
    mov  todayIndex, eax

    ;------------- 1. expired -------------
    mColor lightRed
    mPrintLn "  [1] EXPIRED MEDICINES (remove from shelf):"
    mColor white
    mov  found, 0
    mov  ecx, medCount
    mov  esi, OFFSET medList
exp_loop:
    movzx eax, (Medicine PTR [esi]).flags
    bt   eax, FLAG_EXP
    jnc  exp_next
    INVOKE PrintMedicineRow, esi
    inc  found
exp_next:
    add  esi, SIZEOF Medicine
    loop exp_loop
    cmp  found, 0
    jne  soon_part
    mPrintLn "      None."

    ;------------- 2. expiring within SOON_MONTHS -------------
soon_part:
    call Crlf
    mColor yellow
    mPrintLn "  [2] EXPIRING WITHIN 3 MONTHS:"
    mColor white
    mov  found, 0
    mov  ecx, medCount
    mov  esi, OFFSET medList
soon_loop:
    movzx eax, (Medicine PTR [esi]).expiry.packed
    INVOKE GetMonthIndex, eax
    sub  eax, todayIndex            ; months left
    jl   soon_next                  ; already expired
    cmp  eax, SOON_MONTHS
    jg   soon_next
    INVOKE PrintMedicineRow, esi
    inc  found
soon_next:
    add  esi, SIZEOF Medicine
    dec  ecx
    jnz  soon_loop
    cmp  found, 0
    jne  low_part
    mPrintLn "      None."

    ;------------- 3. low stock -------------
low_part:
    call Crlf
    mColor yellow
    mPrint "  [3] LOW STOCK (less than "
    mov  eax, LOW_STOCK
    call WriteDec
    mPrintLn " units):"
    mColor white
    mov  found, 0
    mov  ecx, medCount
    mov  esi, OFFSET medList
low_loop:
    movzx eax, (Medicine PTR [esi]).flags
    test eax, MASK_LOW
    jz   low_next
    INVOKE PrintMedicineRow, esi
    inc  found
low_next:
    add  esi, SIZEOF Medicine
    loop low_loop
    cmp  found, 0
    jne  alerts_end
    mPrintLn "      None."
alerts_end:
    ret
ShowAlerts ENDP

;---------------------------------------------------------------------
; BuildCategoryStats
; Fills the 2-D array catStats[row][col] using
; base-index-scale addressing [rowBase + col*4].
; Receives: nothing
; Returns:  nothing
;---------------------------------------------------------------------
BuildCategoryStats PROC USES eax ebx ecx edx esi edi
    ; clear the table with REP STOSD
    mov  edi, OFFSET catStats
    mov  ecx, NUM_CATS * 2
    xor  eax, eax
    cld
    rep  stosd

    mov  ecx, medCount
    jecxz stats_done
    mov  esi, OFFSET medList
stats_loop:
    movzx eax, (Medicine PTR [esi]).category
    shl  eax, 3                     ; row * ROW_BYTES (8)
    mov  ebx, OFFSET catStats
    add  ebx, eax                   ; EBX = address of the row
    mov  edi, 0                     ; column 0: count
    inc  DWORD PTR [ebx + edi*4]
    mov  edi, 1                     ; column 1: units
    mov  edx, (Medicine PTR [esi]).quantity
    add  [ebx + edi*4], edx
    add  esi, SIZEOF Medicine
    loop stats_loop
stats_done:
    ret
BuildCategoryStats ENDP

;---------------------------------------------------------------------
; ShowReports
; Menu option 10: inventory summary report.
; Receives: nothing
; Returns:  nothing
;---------------------------------------------------------------------
ShowReports PROC USES eax ebx ecx edx esi edi
    LOCAL maxQty:DWORD, minQty:DWORD, maxPtr:DWORD, minPtr:DWORD
    mColor lightGreen
    mPrintLn "  ======================== INVENTORY REPORT ========================"
    mColor white
    cmp  medCount, 0
    jne  report_start
    mPrintLn "  The inventory is empty."
    ret
report_start:
    ;---- total value (FPU) and total units ----
    fldz
    fstp invValue
    mov  totalUnits, 0
    mov  ecx, medCount
    mov  esi, OFFSET medList
value_loop:
    fld  (Medicine PTR [esi]).price         ; ST0 = price
    fild (Medicine PTR [esi]).quantity      ; ST0 = qty, ST1 = price
    fmul                                    ; ST0 = price * qty
    fadd invValue                           ; ST0 = running total
    fstp invValue
    mov  eax, (Medicine PTR [esi]).quantity
    add  totalUnits, eax
    add  esi, SIZEOF Medicine
    loop value_loop

    mPrint "   Medicines in inventory : "
    mov  eax, medCount
    call WriteDec
    call Crlf
    mPrint "   Total units in stock   : "
    mov  eax, totalUnits
    call WriteDec
    call Crlf
    mPrint "   Total stock value      : "
    INVOKE PrintMoney, ADDR invValue
    call Crlf
    INVOKE CountAlerts
    mPrint "   Low stock items        : "
    call WriteDec
    call Crlf
    mPrint "   Expired items          : "
    mov  eax, edx
    call WriteDec
    call Crlf

    ;---- highest and lowest stock using CMOVcc ----
    mov  esi, OFFSET medList
    mov  eax, (Medicine PTR [esi]).quantity
    mov  maxQty, eax
    mov  minQty, eax
    mov  maxPtr, esi
    mov  minPtr, esi
    mov  ecx, medCount
minmax_loop:
    mov  eax, (Medicine PTR [esi]).quantity
    mov  ebx, maxQty
    mov  edx, maxPtr
    cmp  eax, ebx
    cmovg ebx, eax                  ; new maximum?
    cmovg edx, esi
    mov  maxQty, ebx
    mov  maxPtr, edx
    mov  ebx, minQty
    mov  edx, minPtr
    cmp  eax, ebx
    cmovl ebx, eax                  ; new minimum?
    cmovl edx, esi
    mov  minQty, ebx
    mov  minPtr, edx
    add  esi, SIZEOF Medicine
    dec  ecx
    jnz  minmax_loop

    mPrint "   Highest stock          : "
    mov  edx, maxPtr
    lea  edx, (Medicine PTR [edx]).medName
    call WriteString
    mPrint " ("
    mov  eax, maxQty
    call WriteDec
    mPrintLn " units)"
    mPrint "   Lowest stock           : "
    mov  edx, minPtr
    lea  edx, (Medicine PTR [edx]).medName
    call WriteString
    mPrint " ("
    mov  eax, minQty
    call WriteDec
    mPrintLn " units)"

    ;---- sales in this session ----
    call Crlf
    mColor lightCyan
    mPrintLn "   ---- Sales this session ----"
    mColor white
    mPrint "   Bills issued           : "
    mov  eax, billCount
    call WriteDec
    call Crlf
    mPrint "   Units sold             : "
    mov  eax, unitsSold
    call WriteDec
    call Crlf
    mPrint "   Total sales            : "
    INVOKE PrintMoney, ADDR sessionSales
    call Crlf

    ;---- category table from the 2-D arrays ----
    INVOKE BuildCategoryStats
    call Crlf
    mColor lightCyan
    mPrintLn "   ---- Category summary ----"
    mPrintLn "   Category      Items    Units"
    mColor white
    mov  ecx, 0                     ; row
cat_row_loop:
    mPrint "   "
    mov  eax, ecx
    mov  ebx, CAT_LEN
    mul  ebx
    mov  esi, OFFSET categoryNames
    lea  edx, [esi + eax]           ; name of this row
    INVOKE PrintPadded, edx, 14
    mov  ebx, ecx
    shl  ebx, 3                     ; row * 8
    add  ebx, OFFSET catStats
    mov  edi, 0
    mov  eax, [ebx + edi*4]         ; catStats[row][0]
    INVOKE PrintDecPadded, eax, 9
    mov  edi, 1
    mov  eax, [ebx + edi*4]         ; catStats[row][1]
    call WriteDec
    call Crlf
    inc  ecx
    cmp  ecx, NUM_CATS
    jl   cat_row_loop
    ret
ShowReports ENDP

END
