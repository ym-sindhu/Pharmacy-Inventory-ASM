
INCLUDE pharmacy.inc

.data
numBuffer   BYTE 16 DUP(0)          ; buffer for numeric input
yesNoChar   BYTE ?
lcgState    DWORD 12345             ; LCG seed / state
LCG_MULT    = 1103515245            ; LCG multiplier  (a)
LCG_INC     = 12345                 ; LCG increment   (c)
hConsoleOut DWORD 0
cursorPos   COORD <0,0>
sysTime     SYSTEMTIME <>
hundred     REAL8 100.0
paisaTotal  QWORD 0                 ; amount in paisa (64-bit)

.code
;---------------------------------------------------------------------
; ReadNumberInRange
; Reads a whole number, rejects non-digits and values outside
; [minVal, maxVal] and asks again until the input is valid.
; Algorithm: result = result * 10 + digit for every character.
; Receives: minVal, maxVal = allowed range
; Returns:  EAX = the valid number
;---------------------------------------------------------------------
ReadNumberInRange PROC USES ebx ecx edx esi,
        minVal:DWORD, maxVal:DWORD
    LOCAL result:DWORD
read_again:
    mov  edx, OFFSET numBuffer
    mov  ecx, SIZEOF numBuffer
    call ReadString                 ; EAX = number of characters
    mov  ecx, eax
    jecxz bad_input                 ; nothing typed
    cmp  ecx, 9
    jg   bad_input                  ; too long, would overflow
    mov  esi, OFFSET numBuffer
    mov  result, 0
    cld
digit_loop:
    lodsb                           ; AL = next character
    call CheckDigit                    ; CF = 1 if AL is '0'..'9'
    jnc  bad_input
    and  eax, 0Fh                   ; ASCII digit -> value (mask)
    mov  ebx, eax
    mov  eax, result
    mov  edx, 10
    mul  edx                        ; EAX = result * 10
    add  eax, ebx
    mov  result, eax
    loop digit_loop

    mov  eax, result
    cmp  eax, minVal
    jl   out_of_range
    cmp  eax, maxVal
    jg   out_of_range
    ret                             ; valid -> EAX

bad_input:
    mColor lightRed
    mPrint "  Invalid input! Digits only. Try again: "
    mColor white
    jmp  read_again
out_of_range:
    mColor lightRed
    mPrint "  Out of range! Enter "
    mov  eax, minVal
    call WriteDec
    mPrint " to "
    mov  eax, maxVal
    call WriteDec
    mPrint ": "
    mColor white
    jmp  read_again
ReadNumberInRange ENDP

;---------------------------------------------------------------------
; ReadNameInput
; Reads a string and asks again while it is empty.
; Receives: pBuf = buffer address, maxChars = buffer size
; Returns:  EAX = length of the string
;---------------------------------------------------------------------
ReadNameInput PROC USES ecx edx, pBuf:PTR BYTE, maxChars:DWORD
try_again:
    mov  edx, pBuf
    mov  ecx, maxChars
    call ReadString
    cmp  eax, 0
    jne  got_text
    mColor lightRed
    mPrint "  Input cannot be empty. Try again: "
    mColor white
    jmp  try_again
got_text:
    ret
ReadNameInput ENDP

;---------------------------------------------------------------------
; ReadYesNo
; Waits until the user presses Y or N (upper or lower case).
; Receives: nothing
; Returns:  EAX = 1 for Yes, 0 for No
;---------------------------------------------------------------------
ReadYesNo PROC
wait_key:
    call ReadChar                   ; AL = key (no echo)
    and  al, 11011111b              ; lower case -> upper case
    cmp  al, 'Y'
    je   said_yes
    cmp  al, 'N'
    jne  wait_key
    call WriteChar
    call Crlf
    mov  eax, 0
    ret
said_yes:
    call WriteChar
    call Crlf
    mov  eax, 1
    ret
ReadYesNo ENDP

;---------------------------------------------------------------------
; ReadPassword
; Reads a password and shows '*' for each key. Supports Backspace.
; Receives: pBuf = buffer address, maxChars = maximum characters
; Returns:  the password in pBuf (null-terminated)
;---------------------------------------------------------------------
ReadPassword PROC USES eax ecx edi, pBuf:PTR BYTE, maxChars:DWORD
    mov  edi, pBuf
    xor  ecx, ecx                   ; ECX = characters typed
    cld
next_key:
    call ReadChar
    cmp  al, 13                     ; Enter
    je   finished
    cmp  al, 8                      ; Backspace
    je   back_space
    cmp  al, ' '
    jb   next_key                   ; ignore other control keys
    cmp  ecx, maxChars
    jge  next_key                   ; buffer full
    stosb                           ; store character
    inc  ecx
    mov  al, '*'
    call WriteChar
    jmp  next_key
back_space:
    jecxz next_key                  ; nothing to delete
    dec  edi
    dec  ecx
    mov  al, 8
    call WriteChar
    mov  al, ' '
    call WriteChar
    mov  al, 8
    call WriteChar
    jmp  next_key
finished:
    mov  BYTE PTR [edi], 0
    call Crlf
    ret
ReadPassword ENDP

;---------------------------------------------------------------------
; MyStrLen
; Finds the length of a string with REPNE SCASB.
; Receives: pStr = address of a null-terminated string
; Returns:  EAX = number of characters
;---------------------------------------------------------------------
MyStrLen PROC USES ecx edi, pStr:PTR BYTE
    mov  edi, pStr
    xor  al, al                     ; search for the null byte
    mov  ecx, 0FFFFFFFFh
    cld
    repne scasb
    mov  eax, 0FFFFFFFEh
    sub  eax, ecx                   ; length = (-2) - ECX
    ret
MyStrLen ENDP

;---------------------------------------------------------------------
; ToUpperCopy
; Copies a string converting a..z to A..Z (AND mask 11011111b).
; Receives: pSrc = source string, pDst = destination buffer
; Returns:  nothing (copy is in pDst)
;---------------------------------------------------------------------
ToUpperCopy PROC USES eax esi edi, pSrc:PTR BYTE, pDst:PTR BYTE
    mov  esi, pSrc
    mov  edi, pDst
    cld
copy_char:
    lodsb
    cmp  al, 'a'
    jb   store_it
    cmp  al, 'z'
    ja   store_it
    and  al, 11011111b              ; clear bit 5 -> upper case
store_it:
    stosb
    cmp  al, 0
    jne  copy_char
    ret
ToUpperCopy ENDP

;---------------------------------------------------------------------
; CheckDigit
; Checks whether a character is a digit '0'..'9'.
; Receives: AL = character
; Returns:  CF = 1 if AL is a digit, CF = 0 otherwise
;---------------------------------------------------------------------
CheckDigit PROC
    cmp  al, '0'
    jb   not_digit
    cmp  al, '9'
    ja   not_digit
    stc                             ; CF = 1 -> digit
    ret
not_digit:
    clc                             ; CF = 0 -> not a digit
    ret
CheckDigit ENDP

;---------------------------------------------------------------------
; StrEqual
; Compares two strings with REPE CMPSB.
; Receives: pStr1, pStr2 = addresses of the two strings
; Returns:  CF = 1 if the strings are equal, CF = 0 otherwise
;---------------------------------------------------------------------
StrEqual PROC USES eax ecx esi edi, pStr1:PTR BYTE, pStr2:PTR BYTE
    INVOKE MyStrLen, pStr1
    mov  ecx, eax
    inc  ecx                        ; also compare the null terminator
    mov  esi, pStr1
    mov  edi, pStr2
    cld
    repe cmpsb                      ; compare while characters are equal
    jne  not_equal
    stc                             ; CF = 1 -> equal
    ret
not_equal:
    clc                             ; CF = 0 -> different
    ret
StrEqual ENDP

;---------------------------------------------------------------------
; StrContains
; Checks whether pNeedle appears anywhere inside pHay
; (tries every start position and compares with REPE CMPSB).
; Receives: pHay = text to search in, pNeedle = text to find
; Returns:  CF = 1 if found, CF = 0 if not found
;---------------------------------------------------------------------
StrContains PROC USES eax ebx ecx edx esi edi, pHay:PTR BYTE, pNeedle:PTR BYTE
    INVOKE MyStrLen, pNeedle
    mov  ebx, eax                   ; EBX = needle length
    INVOKE MyStrLen, pHay
    sub  eax, ebx                   ; last start position
    jl   not_found                  ; needle longer than text
    mov  ecx, eax
    inc  ecx                        ; ECX = number of start positions
    mov  edx, pHay                  ; EDX = current start position
    cld
try_pos:
    push ecx
    mov  esi, edx
    mov  edi, pNeedle
    mov  ecx, ebx
    repe cmpsb
    pop  ecx
    je   found_it
    inc  edx
    loop try_pos
not_found:
    clc                             ; CF = 0 -> not found
    ret
found_it:
    stc                             ; CF = 1 -> found
    ret
StrContains ENDP

;---------------------------------------------------------------------
; PrintSpaces
; Prints a number of spaces.
; Receives: numSpaces = how many
; Returns:  nothing
;---------------------------------------------------------------------
PrintSpaces PROC USES eax ecx, numSpaces:DWORD
    mov  ecx, numSpaces
    jecxz no_spaces
    mov  al, ' '
space_loop:
    call WriteChar
    loop space_loop
no_spaces:
    ret
PrintSpaces ENDP

;---------------------------------------------------------------------
; PrintPadded
; Prints a string and pads it with spaces up to fieldWidth.
; Receives: pStr = string, fieldWidth = column width
; Returns:  nothing
;---------------------------------------------------------------------
PrintPadded PROC USES eax edx, pStr:PTR BYTE, fieldWidth:DWORD
    mov  edx, pStr
    call WriteString
    INVOKE MyStrLen, pStr
    mov  edx, fieldWidth
    sub  edx, eax
    jle  pad_done
    INVOKE PrintSpaces, edx
pad_done:
    ret
PrintPadded ENDP

;---------------------------------------------------------------------
; PrintDecPadded
; Prints an unsigned number padded with spaces up to fieldWidth.
; Receives: numValue = number, fieldWidth = column width
; Returns:  nothing
;---------------------------------------------------------------------
PrintDecPadded PROC USES eax ebx ecx edx, numValue:DWORD, fieldWidth:DWORD
    mov  eax, numValue
    mov  ebx, 10
    xor  ecx, ecx                   ; ECX = digit count
count_digits:
    xor  edx, edx
    div  ebx
    inc  ecx
    cmp  eax, 0
    jne  count_digits

    mov  eax, numValue
    call WriteDec
    mov  eax, fieldWidth
    sub  eax, ecx
    jle  dec_done
    INVOKE PrintSpaces, eax
dec_done:
    ret
PrintDecPadded ENDP

;---------------------------------------------------------------------
; PrintMoney
; Prints a REAL8 amount as "Rs 1234.50".
; FPU: amount * 100 -> 64-bit paisa, then divided by 100.
; Receives: pValue = address of a REAL8 amount
; Returns:  nothing
;---------------------------------------------------------------------
PrintMoney PROC USES eax ebx ecx edx, pValue:PTR REAL8
    mov  ebx, pValue
    fld  REAL8 PTR [ebx]            ; ST0 = amount
    fmul hundred                    ; ST0 = amount * 100
    fistp paisaTotal                ; store as 64-bit integer (rounded)

    mov  ecx, 100
    mov  eax, DWORD PTR paisaTotal+4    ; high DWORD first
    xor  edx, edx
    div  ecx
    mov  eax, DWORD PTR paisaTotal      ; then low DWORD
    div  ecx                        ; EAX = rupees, EDX = paisa

    mPrint "Rs "
    call WriteDec
    mov  al, '.'
    call WriteChar
    cmp  edx, 10
    jge  two_digits
    mov  al, '0'
    call WriteChar
two_digits:
    mov  eax, edx
    call WriteDec
    ret
PrintMoney ENDP

;---------------------------------------------------------------------
; PrintExpiry
; Unpacks a packed expiry date and prints it as MM/YYYY.
; Receives: packedDate = ((year-2000) SHL 4) OR month
; Returns:  nothing
;---------------------------------------------------------------------
PrintExpiry PROC USES eax ebx, packedDate:DWORD
    mov  ebx, packedDate
    mov  eax, ebx
    and  eax, 0Fh                   ; month = low 4 bits
    cmp  eax, 10
    jge  month_ok
    push eax
    mov  al, '0'
    call WriteChar
    pop  eax
month_ok:
    call WriteDec
    mov  al, '/'
    call WriteChar
    mov  eax, ebx
    shr  eax, 4                     ; year offset = bits 4..11
    and  eax, 0FFh
    add  eax, 2000
    call WriteDec
    ret
PrintExpiry ENDP

;---------------------------------------------------------------------
; MoveCursor
; Moves the console cursor (Win32 SetConsoleCursorPosition).
; Receives: xPos = column, yPos = row
; Returns:  nothing
;---------------------------------------------------------------------
MoveCursor PROC USES eax ecx edx, xPos:DWORD, yPos:DWORD
    INVOKE GetStdHandle, STD_OUTPUT_HANDLE
    mov  hConsoleOut, eax
    mov  eax, xPos
    mov  cursorPos.X, ax
    mov  eax, yPos
    mov  cursorPos.Y, ax
    INVOKE SetConsoleCursorPosition, hConsoleOut, cursorPos
    ret
MoveCursor ENDP

;---------------------------------------------------------------------
; LcgSeed
; Seeds our random generator from GetTickCount.
; Receives: nothing
; Returns:  nothing (lcgState is set)
;---------------------------------------------------------------------
LcgSeed PROC USES eax ecx edx
    INVOKE GetTickCount
    mov  lcgState, eax
    ret
LcgSeed ENDP

;---------------------------------------------------------------------
; LcgNext
; Linear Congruential Generator: X(n+1) = (a * X(n) + c) mod 2^32
; Receives: nothing
; Returns:  EAX = random number 0..32767
;---------------------------------------------------------------------
LcgNext PROC USES edx
    mov  eax, lcgState
    mov  edx, LCG_MULT
    mul  edx                        ; low 32 bits = mod 2^32
    add  eax, LCG_INC
    mov  lcgState, eax
    shr  eax, 16
    and  eax, 7FFFh
    ret
LcgNext ENDP

;---------------------------------------------------------------------
; GenerateBatchCode
; Builds a 32-bit batch code from two LCG numbers.
; Receives: nothing
; Returns:  EAX = batch code
;---------------------------------------------------------------------
GenerateBatchCode PROC USES ebx
    call LcgNext
    mov  ebx, eax
    shl  ebx, 16                    ; first number in the high half
    call LcgNext
    or   eax, ebx                   ; second number in the low half
    ror  eax, 7                     ; mix the bits
    ret
GenerateBatchCode ENDP

;---------------------------------------------------------------------
; ComputeChecksum
; Rotate-XOR checksum used to detect a damaged data file.
; Receives: pData = address of the data, dataBytes = number of bytes
; Returns:  EAX = checksum
;---------------------------------------------------------------------
ComputeChecksum PROC USES ecx edx esi, pData:PTR BYTE, dataBytes:DWORD
    mov  esi, pData
    mov  ecx, dataBytes
    mov  edx, 5A5A5A5Ah             ; starting value
    xor  eax, eax
    cld
    jecxz sum_done
sum_loop:
    lodsb                           ; AL = next byte
    rol  edx, 5
    xor  edx, eax
    loop sum_loop
sum_done:
    add  edx, dataBytes             ; may set Carry
    rcl  edx, 1                     ; rotate the carry in
    rcr  edx, 3
    mov  eax, edx
    ret
ComputeChecksum ENDP

;---------------------------------------------------------------------
; GetTodayPacked
; Gets today's month and year in the packed expiry format.
; Receives: nothing
; Returns:  EAX = ((year-2000) SHL 4) OR month
;---------------------------------------------------------------------
GetTodayPacked PROC USES ecx edx
    INVOKE GetLocalTime, ADDR sysTime
    movzx eax, sysTime.wYear
    sub  eax, 2000
    shl  eax, 4
    movzx edx, sysTime.wMonth
    or   eax, edx
    ret
GetTodayPacked ENDP

;---------------------------------------------------------------------
; GetMonthIndex
; Converts a packed date to year*12 + month, so that two
; dates can be subtracted to get the months between them.
; Receives: packedDate = packed date
; Returns:  EAX = month index
;---------------------------------------------------------------------
GetMonthIndex PROC USES edx, packedDate:DWORD
    mov  eax, packedDate
    shr  eax, 4
    and  eax, 0FFh                  ; year offset
    mov  edx, 12
    mul  edx                        ; EAX = year * 12
    mov  edx, packedDate
    and  edx, 0Fh                   ; month
    add  eax, edx
    ret
GetMonthIndex ENDP

END
