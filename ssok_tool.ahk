; =========================================================
; ssok_tool.ahk 단독 실행 지원
; - ssok.ahk에서 #Include될 때: 기존 동작 그대로
; - ssok_tool.ahk를 직접 실행할 때만: 기존 SSOK 계산기 자동 표시
; =========================================================
global SSOK_ToolStandalone := (A_LineFile = A_ScriptFullPath)

if (SSOK_ToolStandalone)
{
    ; 계산기의 경력기간 탭에서 사용하는 배열만 단독 실행 시 초기화
    if !IsObject(SSOK_CareerSelected)
        SSOK_CareerSelected := []

    ; 스크립트 로드가 끝난 뒤 기존 계산기 GUI를 호출
    SetTimer, SSOK_Tool_StandaloneOpenCalculator, -50
    SetTimer, SSOK_AdminCalendar_StandaloneInit, -150
}
; =========================================================
; Win + F10 : 개인정보 정리
; - 블록 선택이 있으면 선택 영역만 가림 처리
; - 블록 선택이 없으면 Ctrl+A로 전체 문서를 선택하여 문서 전체에서 찾아 가림 처리
; - 휴대전화, 일반전화/팩스, 주민등록번호, 이메일, 카드번호, 긴 계좌/식별번호, 일부 이름 형태를 기본 마스킹
; =========================================================
#F10::
    ; Win 키가 눌린 상태에서 Ctrl+C/Ctrl+A가 섞이면 복사가 실패하는 경우가 있어 먼저 Win 해제 대기
    KeyWait, LWin
    KeyWait, RWin
    Gosub, SSOK_DoPrivacyMask
return

SSOK_DoPrivacyMask:
    SavedClipboard := ClipboardAll
    Clipboard := ""
    SSOK_PrivacySelectionMode := false

    ; 1. 먼저 블록 지정된 선택 영역이 있는지 확인
    if (SSOK_Tool_CopyClipboardText(originalText, 0.35, 2, true) && originalText != "")
        SSOK_PrivacySelectionMode := true

    ; 2. 선택 영역이 없으면 현재 줄이 아니라 문서 전체를 대상으로 처리
    if (originalText = "")
    {
        SSOK_PrivacySelectionMode := false
        SendInput, ^a
        Sleep, 100
        if (!SSOK_Tool_CopyClipboardText(originalText, 0.8, 3, true))
        {
            Clipboard := SavedClipboard
            ToolTip, 클립보드에서 문서 내용을 가져오지 못했습니다.
            SetTimer, SSOK_Tool_RemoveToolTip, -1800
            return
        }
    }

    if (originalText = "")
    {
        Clipboard := SavedClipboard
        ToolTip, 선택 영역 또는 전체 문서에서 처리할 텍스트를 찾지 못했습니다.
        SetTimer, SSOK_Tool_RemoveToolTip, -1800
        return
    }

    maskedText := SSOK_MaskPrivateInfo(originalText, SSOK_PrivacySelectionMode)

    ; 선택 영역 또는 Ctrl+A로 잡힌 전체 문서를 가림 처리 결과로 교체
    if (!SSOK_Tool_SetClipboardTextWithWait(maskedText, 0.7, 3))
    {
        Clipboard := SavedClipboard
        ToolTip, 클립보드에 가림 처리 결과를 담지 못했습니다.
        SetTimer, SSOK_Tool_RemoveToolTip, -1800
        return
    }
    Sleep, 50
    SendInput, ^v
    Sleep, 150
    Clipboard := SavedClipboard
return
SSOK_MaskPrivateInfo(text, forceNameMask := false)
{
    masked := text

    ; 주민등록번호: 900101-1234567 / 9001011234567 -> 900101-1******
    masked := RegExReplace(masked, "(^|[^\d])(\d{6})[- ]?([1-4])\d{6}(?!\d)", "$1$2-$3******")

    ; 휴대전화: 010-2571-7607 / 01025717607 / 010 2571 7607 -> 010-****-7607
    masked := RegExReplace(masked, "(^|[^\d])(01[016789])[-\.\s]*(\d{3,4})[-\.\s]*(\d{4})(?!\d)", "$1$2-****-$4")

    ; 일반전화/팩스: 044-320-0000 / 02-123-4567 -> 044-****-0000
    masked := RegExReplace(masked, "(^|[^\d])(0(?:2|[3-6][1-5]|70|50|80))[-\.\s]*(\d{3,4})[-\.\s]*(\d{4})(?!\d)", "$1$2-****-$4")

    ; 이메일: testuser@korea.kr -> t***@korea.kr
    masked := RegExReplace(masked, "\b([A-Za-z0-9._%+\-])([A-Za-z0-9._%+\-]*)(@[A-Za-z0-9.\-]+\.[A-Za-z]{2,})\b", "$1***$3")

    ; 카드번호: 1234-5678-9012-3456 / 1234567890123456 -> 1234-****-****-3456
    masked := RegExReplace(masked, "(^|[^\d])(\d{4})[- ]?(\d{4})[- ]?(\d{4})[- ]?(\d{4})(?!\d)", "$1$2-****-****-$5")

    ; 사업자등록번호: 하이픈 형식이 분명하거나 같은 줄에 항목명이 있을 때만 처리합니다.
    masked := RegExReplace(masked, "(^|[^\d])(\d{3})-(\d{2})-(\d{5})(?!\d)", "$1$2-**-*****")
    masked := SSOK_MaskContextualBusinessNumbers(masked)

    ; 긴 숫자는 계좌·식별번호 항목명이 같은 줄에 있고 번호 형식이 맞을 때만 처리합니다.
    ; 금액·예산·일반 관리 숫자가 계좌번호로 잘못 가려지는 것을 방지합니다.
    masked := SSOK_MaskContextualLongNumbers(masked)

    ; 블록 지정 시에도 성명 표지 또는 한 줄짜리 이름 형태가 확인될 때만 이름을 처리합니다.
    if (forceNameMask)
        masked := SSOK_MaskThreeCharKoreanNamesInText(masked)
    else
        masked := SSOK_MaskNamesInSensitiveLines(masked)

    return masked
}

SSOK_MaskNamesInSensitiveLines(text)
{
    result := ""
    expectNameOnNextLine := false
    lineBreak := SSOK_DetectLineBreak(text)
    normalizedText := SSOK_NormalizeLineBreaksForParse(text)
    Loop, Parse, normalizedText, `n
    {
        line := A_LoopField
        trimmedLine := Trim(line)
        if SSOK_HasNameLabel(line)
        {
            line := SSOK_MaskLabeledNamesInLine(line)
            expectNameOnNextLine := RegExMatch(trimmedLine, "^(대상|참석자|참여자|학생명|성명|성\s*명|명단|이름)\s*[:：]?$")
        }
        else if (expectNameOnNextLine && SSOK_IsSimpleNameLine(line))
        {
            line := SSOK_MaskSimpleNameLine(line)
            expectNameOnNextLine := false
        }
        else
            expectNameOnNextLine := false

        if (A_Index = 1)
            result := line
        else
            result .= lineBreak . line
    }
    return result
}

SSOK_MaskThreeCharKoreanNamesInText(text)
{
    result := ""
    lineBreak := SSOK_DetectLineBreak(text)
    normalizedText := SSOK_NormalizeLineBreaksForParse(text)
    Loop, Parse, normalizedText, `n
    {
        line := A_LoopField
        if SSOK_HasNameLabel(line)
            line := SSOK_MaskLabeledNamesInLine(line)
        else if SSOK_IsSimpleNameLine(line)
            line := SSOK_MaskSimpleNameLine(line)

        if (A_Index = 1)
            result := line
        else
            result .= lineBreak . line
    }
    return result
}

SSOK_HasNameLabel(line)
{
    return RegExMatch(line, "(대상|참석자|참여자|학생명|성명|성\s*명|명단|이름)")
}

SSOK_MaskLabeledNamesInLine(line)
{
    pos := 1
    out := ""
    pattern := "O)((?:참석자\s*명단|참여자\s*명단|학생\s*명단|대상|참석자|참여자|학생명|성명|성\s*명|명단|이름)\s*(?:[:：]\s*)?(?:(?:학생|교직원|학부모|보호자)\s*)?)([가-힣]{2,4})"
    while RegExMatch(line, pattern, m, pos)
    {
        name := m.Value(2)
        start := m.Pos(2)
        out .= SubStr(line, pos, start - pos)
        if SSOK_IsMaskableKoreanName(name)
            out .= SubStr(name, 1, 1) . SSOK_RepeatStar(StrLen(name) - 1)
        else
            out .= name
        pos := start + m.Len(2)
    }
    out .= SubStr(line, pos)
    return out
}

SSOK_IsSimpleNameLine(line)
{
    if !RegExMatch(line, "O)^\s*(?:(?:\d+)[.)]\s*|[-·?○□]\s*)?([가-힣]{2,4})\s*$", m)
        return false
    return SSOK_IsLikelyKoreanName(m.Value(1))
}

SSOK_MaskSimpleNameLine(line)
{
    if !RegExMatch(line, "O)^(\s*(?:(?:\d+)[.)]\s*|[-·?○□]\s*)?)([가-힣]{2,4})(\s*)$", m)
        return line
    name := m.Value(2)
    if !SSOK_IsLikelyKoreanName(name)
        return line
    return m.Value(1) . SubStr(name, 1, 1) . SSOK_RepeatStar(StrLen(name) - 1) . m.Value(3)
}

SSOK_IsLikelyKoreanName(word)
{
    if !SSOK_IsMaskableKoreanName(word)
        return false

    commonWords := "신청서|보고서|계획서|확인서|안내문|준비물|제출물|결과물|담당자|신청자|참여자|대상자|보호자|교육비|운영비|재료비|교통비|급식비|예산액|총액|금액|잔액|일정표|시간표|출석부|명단표|연락처|휴대폰|전화기|이메일|학교명|기관명|주소지|문서명|업무명|학생수|학급수|전화번호|계좌번호|생년월일|주민번호"
    if RegExMatch(word, "^(" . commonWords . ")$")
        return false

    if RegExMatch(word, "^(남궁|황보|제갈|선우|서문|독고|동방)[가-힣]{1,2}$")
        return true
    return RegExMatch(word, "^[김이박최정강조윤장임한오서신권황안송전홍유고문양손배백허남심노하곽성차주우구민진지엄채원천방공현함변염여추도소석선설마길연위표명기반라왕금옥육인맹제모탁국어은편용예경봉사부가복태목형피두감음빈동호]{1}[가-힣]{1,2}$")
}

SSOK_MaskContextualLongNumbers(text)
{
    result := ""
    lineBreak := SSOK_DetectLineBreak(text)
    normalizedText := SSOK_NormalizeLineBreaksForParse(text)
    Loop, Parse, normalizedText, `n
    {
        line := A_LoopField
        if RegExMatch(line, "(계좌\s*번호|계좌번호|입금\s*계좌|환불\s*계좌|계좌|통장|학번|사번|교직원\s*번호|직원\s*번호|접수\s*번호|증서\s*번호)")
            line := SSOK_MaskLongNumbersInContextLine(line)

        if (A_Index = 1)
            result := line
        else
            result .= lineBreak . line
    }
    return result
}

SSOK_MaskContextualBusinessNumbers(text)
{
    result := ""
    lineBreak := SSOK_DetectLineBreak(text)
    normalizedText := SSOK_NormalizeLineBreaksForParse(text)
    Loop, Parse, normalizedText, `n
    {
        line := A_LoopField
        if RegExMatch(line, "(사업자\s*등록\s*번호|사업자\s*번호)")
            line := RegExReplace(line, "(^|[^\d])(\d{3})[- ]?(\d{2})[- ]?(\d{5})(?!\d)", "$1$2-**-*****")

        if (A_Index = 1)
            result := line
        else
            result .= lineBreak . line
    }
    return result
}

SSOK_MaskLongNumbersInContextLine(line)
{
    pos := 1
    out := ""
    while RegExMatch(line, "O)(?<!\d)(\d(?:[- ]?\d){8,18})(?!\d)", m, pos)
    {
        raw := m.Value(1)
        start := m.Pos(1)
        len := m.Len(1)
        digits := RegExReplace(raw, "[^0-9]", "")
        following := SubStr(line, start + len, 2)
        out .= SubStr(line, pos, start - pos)

        if (StrLen(digits) >= 10 && StrLen(digits) <= 16 && !RegExMatch(following, "^\s*(원|만원|천원)"))
            out .= SubStr(digits, 1, 3) . SSOK_RepeatStar(StrLen(digits) - 6) . SubStr(digits, StrLen(digits) - 2)
        else
            out .= raw
        pos := start + len
    }
    out .= SubStr(line, pos)
    return out
}

SSOK_DetectLineBreak(text)
{
    if InStr(text, "`r`n")
        return "`r`n"
    if InStr(text, "`n")
        return "`n"
    if InStr(text, "`r")
        return "`r"
    return "`r`n"
}

SSOK_NormalizeLineBreaksForParse(text)
{
    text := StrReplace(text, "`r`n", "`n")
    text := StrReplace(text, "`r", "`n")
    return text
}


SSOK_MaskThreeCharKoreanNamesInLine(line)
{
    pos := 1
    out := ""
    while RegExMatch(line, "O)([가-힣]{3})", m, pos)
    {
        word := m.Value(1)
        start := m.Pos(1)
        len := m.Len(1)
        out .= SubStr(line, pos, start - pos)

        __prevChar := (start > 1) ? SubStr(line, start - 1, 1) : ""
        __nextChar := SubStr(line, start + len, 1)
        if (RegExMatch(__prevChar, "[가-힣]") || RegExMatch(__nextChar, "[가-힣]"))
        {
            out .= word
            pos := start + len
            continue
        }

        __protected := SSOK_GetProtectedTitleAt(line, start)
        if (__protected != "")
        {
            out .= __protected
            pos := start + StrLen(__protected)
            continue
        }

        if (SSOK_IsMaskableKoreanName(word))
            out .= SubStr(word, 1, 1) . "**"
        else
            out .= word

        pos := start + len
    }
    out .= SubStr(line, pos)
    return out
}

SSOK_MaskKoreanNamesInLine(line)
{
    pos := 1
    out := ""
    while RegExMatch(line, "O)([가-힣]{2,4})", m, pos)
    {
        word := m.Value(1)
        start := m.Pos(1)
        len := m.Len(1)
        out .= SubStr(line, pos, start - pos)

        ; 긴 한글 단어의 일부(예: 전문상담사 중 전문상담)만 잘려 이름처럼 마스킹되는 것을 방지
        __prevChar := (start > 1) ? SubStr(line, start - 1, 1) : ""
        __nextChar := SubStr(line, start + len, 1)
        if (RegExMatch(__prevChar, "[가-힣]") || RegExMatch(__nextChar, "[가-힣]"))
        {
            out .= word
            pos := start + len
            continue
        }

        ; 직책/역할 단어가 5글자 이상이면 기존 [가-힣]{2,4} 검색에서
        ; 앞 4글자만 잘려 이름처럼 마스킹되는 문제가 있습니다.
       ; 예: 전문상담사 -> 전문상담 + 사 로 인식되어 전***사 처리됨
        ; 따라서 현재 위치에서 보호 단어가 시작하면 전체 단어를 그대로 보존합니다.
        __protected := SSOK_GetProtectedTitleAt(line, start)
        if (__protected != "")
        {
            out .= __protected
            pos := start + StrLen(__protected)
            continue
        }

        if (SSOK_IsMaskableKoreanName(word))
            out .= SubStr(word, 1, 1) . SSOK_RepeatStar(StrLen(word) - 1)
        else
            out .= word

        pos := start + len
    }
    out .= SubStr(line, pos)
    return out
}

SSOK_GetProtectedTitleAt(line, start)
{
    ; 긴 단어를 먼저 검사해야 전문상담사/전문상담교사처럼 긴 직책이 잘리지 않습니다.
    titles := "전문상담교사|전문상담사|상담교사|부장교사|인솔교사|행정실장|보건교사|영양교사|사서교사|특수교사|기간제교사|담임교사|행정실|행정직|전문강사|외부강사|교직원|교육공무직|인솔자|상담사|담임|교사|교감|교장|주무관|공무원|강사|직원|학부모|보호자|학생|대상|참석자|참여자|성명|명단|이름|번호|학번|내역|건명|일시|장소|내용|소요예산|품의내역서|참여동의서|식문화체험|제과제빵체험"
    rest := SubStr(line, start)
    Loop, Parse, titles, |
    {
        t := A_LoopField
        if (SubStr(rest, 1, StrLen(t)) = t)
            return t
    }
    return ""
}

SSOK_IsMaskableKoreanName(word)
{
    exclude := "전문상담사|상담교사|상담사|인솔교사|인솔자|담임교사|담임|교사|교감|교장|부장교사|행정실장|행정실|행정직|주무관|공무원|강사|전문강사|외부강사|직원|교직원|학부모|보호자|학생|대상|참석자|참여자|성명|명단|이름|번호|학번|내역|건명|일시|장소|내용|소요예산|품의내역서|참여동의서|식문화체험|제과제빵체험"
    if RegExMatch(word, "^(" . exclude . ")$")
        return false
    if RegExMatch(word, "^[가-힣][\*ㅇ○O]{1,3}$")
        return false
    return true
}

SSOK_RepeatStar(n)
{
    s := ""
    Loop, %n%
        s .= "*"
    return s
}
; --- 쏘옥 Win+F1 1~12번 빠른 입력 도우미  ---
; =========================================================
; 쏘옥 Win+F1 1~12번 빠른 입력 도우미
; AutoHotkey v1.1 전용
;
; 저장 위치:
; - AHK 실행 시: AHK 파일이 있는 폴더\ssok.ini
; - EXE 실행 시: C:\SSOK\ssok.ini
;
; 기능:
; - Win+F1 누르면 1~12번 빠른 입력 도우미 표시
; - 1~7번은 사용자가 직접 수정 가능
; - 기존 6번/7번 문구는 새 5번/6번으로 자동 이동
; - 7번은 사용자 문구 저장/입력
; - 8번은 날짜 / 요일 / 기간 계산 실행
;   * 블록 지정 있음: 선택한 날짜를 요일 보정, 날짜~날짜는 기간 계산
;   * 블록 지정 없음: 오늘 날짜(요일) 현재 시간 입력
; - 9번은 특수문자 자동 입력
; - 1~9번은 숫자키 실행, 10~12번은 오른쪽 저장&&입력 버튼 실행
; - 여러 줄 입력/저장/붙여넣기 지원
; - IniWrite 사용 안 함
; - ssok.ini 자동 생성
; =========================================================


; =========================================================
; Win + F3 : Gemini AI 도우미
; =========================================================
#F3::
    SSOK_ToolDynamicLabel := "SSOK_WinHelp_CancelDirect"
    if IsLabel(SSOK_ToolDynamicLabel)
        Gosub, %SSOK_ToolDynamicLabel%
    Gosub, SSOK_DoF3
return

SSOK_DoF1:
    Gosub, QI_Init

    ; Win+F1 창 자체가 활성화된 상태에서 다시 눌러도
    ; 원래 작업 창을 잃지 않도록 대상 HWND를 보호합니다.
    QICurrentTargetHwnd := WinExist("A")
    if (QICurrentTargetHwnd != "" && QICurrentTargetHwnd != QIQuickHwnd)
        QILastTargetHwnd := QICurrentTargetHwnd

    Gosub, QI_LoadTexts
    Gosub, QI_MakeTodayDate
    Gosub, QI_MakeSpecialText
    Gosub, QI_ShowGui
return


; =========================================================
; QI 기본 설정
; =========================================================
QI_Init:
    QIIni := SSOK_IniFile

    ; Win+F1 하단 이미지 기본 링크 - AHK 소스 기본값
    ; ssok.ini에 저장된 값이 있으면 INI 값을 우선합니다.
    QI_DefaultImage12 := "https://www.sje.go.kr/images/T1/sub/img_ci_logo04.png"
    QI_DefaultImage13 := "https://www.sje.go.kr/images/T1/sub/img_ci_logo05.png"
    QI_DefaultImage14 := "https://www.sje.go.kr/images/T1/sub/img_ci_character6.png"
    QI_DefaultImage15 := "https://www.sje.go.kr/images/T1/sub/img_ci_character5.png"
    FileEncoding, UTF-8

    ; 이미지 설정은 Win+F1을 다시 열거나 붙여넣은 뒤에도 유지되어야 합니다.
    ; 기존 값을 먼저 읽고, 그 다음 텍스트 변수만 초기화합니다.
    QI_LoadImageSettings()

    QIText1 := ""
    QIText2 := ""
    QIText3 := ""
    QIText4 := ""
    QIText5 := ""
    QIText6 := ""
    QIText7 := ""
    QIText10 := ""
    QIText11 := ""
    QIText12 := ""
    QIImageIni := QIIni
    QITodayText := ""
    QISpecialText := ""
    QINumber := ""

    ; Win+F1 입력 후 창 유지 설정: 기본값은 "해제"
    QIPinMode := 0
return


; =========================================================
; 기본값 설정
; - 1~7번 문구 기본값 설정
; =========================================================
QI_SetDefaults:
    QIDefault1 := "여기에 [자주 사용하는문구]를 입력하시고 오른쪽 [저장&입력]을 누르세요"
    QIDefault2 := "숫자키 1~9번으로 바로 입력할 수 있습니다"
    QIDefault3 := "개인정보는 유출되지 않도록 주의해주세요"
    QIDefault4 := "업무로 바쁘신 와중에도 적극적으로 협조해 주셔서 감사합니다.`r`n관련하여 문의 사항이 있으시면 언제든 연락 주십시오.`r`n000 드림"
    QIDefault5 := "세종 교육 발전을 위해 협조해 주셔서 늘 감사합니다.`r`n오늘도 보람찬 하루 보내시길 바랍니다.`r`nOOO 드림"
    QIDefault6 := "주소 세종특별자치시 보람동 한누리대로 2154 (우편번호 30151)`r`n전화 044-320-0000`r`n팩스 044-320-0000"
    QIDefault7 := "예시) 메일 dodammid@korea.kr"
    QIDefault10 := "여기에 [자주 사용하는문구]를 입력하시고 오른쪽 [저장&입력]을 누르세요"
    QIDefault11 := "여기에 [자주 사용하는문구]를 입력하시고 오른쪽 [저장&입력]을 누르세요"
    QIDefault12 := "여기에 [자주 사용하는문구]를 입력하시고 오른쪽 [저장&입력]을 누르세요"
return


; =========================================================
; 오늘 날짜 만들기
; 예: 2026. 5. 5.(화) 14:30
; =========================================================
QI_MakeTodayDate:
    FormatTime, QIYear,, yyyy
    FormatTime, QIMonth,, M
    FormatTime, QIDay,, d

    if (A_WDay = 1)
        QIYoil := "일"
    else if (A_WDay = 2)
        QIYoil := "월"
    else if (A_WDay = 3)
        QIYoil := "화"
    else if (A_WDay = 4)
        QIYoil := "수"
    else if (A_WDay = 5)
        QIYoil := "목"
    else if (A_WDay = 6)
        QIYoil := "금"
    else if (A_WDay = 7)
        QIYoil := "토"

    FormatTime, QITime,, HH:mm
    QITodayText := QIYear . ". " . QIMonth . ". " . QIDay . ".(" . QIYoil . ") " . QITime
return


; =========================================================
; 9번 특수문자 만들기
; =========================================================
QI_MakeSpecialText:
    QISpecialText := "「법」【근거】〔 〕《 》『』?√◎º?·???○○□□◇△▽▷■■●◆▶▲▼- ? ☞“참고”※℃㎜㎝㎞㎡㎤㎟㎏ ㈜÷×←↑↓ ↔"
return


; =========================================================
; ssok.ini 파일이 없으면 자동 생성
; =========================================================
QI_EnsureIni:
    if (QIIni = "")
        Gosub, QI_Init

    Gosub, QI_SetDefaults

    if !FileExist(QIIni)
    {
        QIText1 := QIDefault1
        QIText2 := QIDefault2
        QIText3 := QIDefault3
        QIText4 := QIDefault4
        QIText5 := QIDefault5
        QIText6 := QIDefault6
        QIText7 := QIDefault7
        QIText10 := QIDefault10
        QIText11 := QIDefault11
        QIText12 := QIDefault12

        Gosub, QI_WriteIniFile

        if !FileExist(QIIni)
        {
            MsgBox, 48, 쏘옥 저장 오류, ssok.ini 파일을 만들 수 없습니다.`n`n저장 위치:`n%QIIni%`n`n이 폴더가 쓰기 금지되어 있거나 권한이 없을 수 있습니다.
        }
    }
return


; =========================================================
; 저장된 문구 불러오기
; - 여러 줄 저장값도 복원함
; - 기존 Text6/Text7 문구를 새 Text5/Text6으로 자동 이동
; - 기존 Text8에 있던 문구도 필요한 경우 새 Text6으로 이동
; =========================================================
QI_LoadTexts:
    if (QIIni = "")
        Gosub, QI_Init

    Gosub, QI_SetDefaults
    Gosub, QI_EnsureIni

    ; 이미지 정보도 별도 INI를 만들지 않고 기존 ssok.ini에서 유지합니다.
    QI_LoadImageSettings()

    QIText1 := QIDefault1
    QIText2 := QIDefault2
    QIText3 := QIDefault3
    QIText4 := QIDefault4
    QIText5 := QIDefault5
    QIText6 := QIDefault6
    QIText7 := QIDefault7
    QIText10 := QIDefault10
    QIText11 := QIDefault11
    QIText12 := QIDefault12

    QIOldText1 := ""
    QIOldText2 := ""
    QIOldText3 := ""
    QIOldText4 := ""
    QIOldText5 := ""
    QIOldText6 := ""
    QIOldText7 := ""
    QIOldText8 := ""
    QIOldText10 := ""
    QIOldText11 := ""
    QIOldText12 := ""

    QIHas1 := 0
    QIHas2 := 0
    QIHas3 := 0
    QIHas4 := 0
    QIHas5 := 0
    QIHas6 := 0
    QIHas7 := 0
    QIHas8 := 0
    QIHas10 := 0
    QIHas11 := 0
    QIHas12 := 0

    QIRawText := ""
    FileRead, QIRawText, %QIIni%

    if ErrorLevel
    {
        MsgBox, 48, 쏘옥 읽기 오류, ssok.ini 파일을 읽을 수 없습니다.`n`n위치:`n%QIIni%
        return
    }

    Loop, Parse, QIRawText, `n, `r
    {
        QILine := A_LoopField
        QILine := StrReplace(QILine, Chr(0xFEFF), "")

        if (SubStr(QILine, 1, 6) = "Text1=")
        {
            QIOldText1 := QI_DecodeText(SubStr(QILine, 7))
            QIHas1 := 1
        }
        else if (SubStr(QILine, 1, 6) = "Text2=")
        {
            QIOldText2 := QI_DecodeText(SubStr(QILine, 7))
            QIHas2 := 1
        }
        else if (SubStr(QILine, 1, 6) = "Text3=")
        {
            QIOldText3 := QI_DecodeText(SubStr(QILine, 7))
            QIHas3 := 1
        }
        else if (SubStr(QILine, 1, 6) = "Text4=")
        {
            QIOldText4 := QI_DecodeText(SubStr(QILine, 7))
            QIHas4 := 1
        }
        else if (SubStr(QILine, 1, 6) = "Text5=")
        {
            QIOldText5 := QI_DecodeText(SubStr(QILine, 7))
            QIHas5 := 1
        }
        else if (SubStr(QILine, 1, 6) = "Text6=")
        {
            QIOldText6 := QI_DecodeText(SubStr(QILine, 7))
            QIHas6 := 1
        }
        else if (SubStr(QILine, 1, 6) = "Text7=")
        {
            QIOldText7 := QI_DecodeText(SubStr(QILine, 7))
            QIHas7 := 1
        }
        else if (SubStr(QILine, 1, 6) = "Text8=")
        {
            QIOldText8 := QI_DecodeText(SubStr(QILine, 7))
            QIHas8 := 1
        }
        else if (SubStr(QILine, 1, 7) = "Text10=")
        {
            QIOldText10 := QI_DecodeText(SubStr(QILine, 8))
            QIHas10 := 1
        }
        else if (SubStr(QILine, 1, 7) = "Text11=")
        {
            QIOldText11 := QI_DecodeText(SubStr(QILine, 8))
            QIHas11 := 1
        }
        else if (SubStr(QILine, 1, 7) = "Text12=")
        {
            QIOldText12 := QI_DecodeText(SubStr(QILine, 8))
            QIHas12 := 1
        }
    }

    if (QIHas1)
        QIText1 := QIOldText1
    if (QIHas2)
        QIText2 := QIOldText2
    if (QIHas3)
        QIText3 := QIOldText3
    if (QIHas4)
        QIText4 := QIOldText4

    ; -----------------------------------------------------
    ; 구조 자동 보정
    ; 이전 구조: 5번 빈칸 / 6번 감사문구1 / 7번 감사문구2 / 8번 오늘 날짜
    ; 새 구조  : 5번 감사문구1 / 6번 감사문구2 / 7번 직접입력 / 8번 날짜처리 / 9번 특수문자
    ; -----------------------------------------------------
    if (QIHas5 && QIOldText5 != "")
    {
        ; 사용자가 이미 5번에 직접 넣은 값이 있으면 보존
        QIText5 := QIOldText5

        if (QIHas6 && QIOldText6 != "")
            QIText6 := QIOldText6
        else if (QIHas7 && QIOldText7 != "")
            QIText6 := QIOldText7
        else if (QIHas8 && QIOldText8 != "")
            QIText6 := QIOldText8
        else
            QIText6 := QIDefault6
    }
    else
    {
        ; 5번이 비어 있으면 기존 6번/7번을 5번/6번으로 당김
        if (QIHas6 && QIOldText6 != "")
            QIText5 := QIOldText6
        else if (QIHas7 && QIOldText7 != "")
            QIText5 := QIOldText7
        else
            QIText5 := QIDefault5

        if (QIHas7 && QIOldText7 != "")
            QIText6 := QIOldText7
        else if (QIHas8 && QIOldText8 != "")
            QIText6 := QIOldText8
        else if (QIHas6 && QIOldText6 != "" && QIOldText6 != QIText5)
            QIText6 := QIOldText6
        else
            QIText6 := QIDefault6
    }

    ; -----------------------------------------------------
    ; 4~6번 예전 한 줄 기본문구 → 새 여러 줄 기본문구 자동 전환
    ; 사용자가 직접 수정한 값은 그대로 보존합니다.
    ; -----------------------------------------------------
    QIOldDefault4 := "업무로 바쁘신 와중에도 적극적으로 협조해 주셔서 감사합니다. 관련하여 문의 사항이 있으시면 언제든 연락 주십시오. 000 드림"
    QIOldDefault5 := "세종 교육 발전을 위해 협조해 주셔서 늘 감사합니다. 오늘도 보람찬 하루 보내시길 바랍니다. OOO 드림"
    QIOldDefault6 := "예시) 주소 세종특별자치시 보람동 한누리대로 2154 (우편번호 30151) 전화 044-320-0000 팩스 044-320-0000"

    if (QIText4 = QIOldDefault4)
        QIText4 := QIDefault4
    if (QIText5 = QIOldDefault5)
        QIText5 := QIDefault5
    if (QIText6 = QIOldDefault6)
        QIText6 := QIDefault6

    if (QIHas7 && QIOldText7 != "")
        QIText7 := QIOldText7
    if (QIHas10)
        QIText10 := QIOldText10
    if (QIHas11)
        QIText11 := QIOldText11
    if (QIHas12)
        QIText12 := QIOldText12

    ; -----------------------------------------------------
    ; 2026-09-23 임시 변경 버전을 실행한 경우에만 원래 기본값으로 복원
    ; - 5번 기관명 안내문 -> 기존 감사문구
    ; - 9번으로 옮겨졌던 기본 감사문구 -> 기본 입력 안내문
    ; 사용자가 직접 만든 다른 문구는 건드리지 않습니다.
    ; -----------------------------------------------------
    QITempSchoolPrompt := "기관명을 입력하세요 (예: 도담중학교)"
    QIOldThankText := "세종 교육 발전을 위해 협조해 주셔서 늘 감사합니다.`r`n오늘도 보람찬 하루 보내시길 바랍니다.`r`nOOO 드림"
    QIPreviousOneLineThankText := "세종 교육 발전을 위해 협조해 주셔서 늘 감사합니다. 오늘도 보람찬 하루 보내시길 바랍니다. OOO 드림"

    ; 이전 기본값만 현재 3줄 기본 문구로 변경합니다.
    ; 사용자가 직접 만든 5번 문구는 그대로 둡니다.
    if (QIHas5 && (QIOldText5 = QITempSchoolPrompt || QIOldText5 = QIOldThankText || QIOldText5 = QIPreviousOneLineThankText))
        QIText5 := QIDefault5

    ; 임시 버전에서 9번으로 이동했던 감사문구만 원래 기본 안내문으로 복원
    if (QIHas11 && QIOldText11 = QIOldThankText)
        QIText11 := QIDefault11

    ; 보정된 구조를 ssok.ini에 다시 저장
    Gosub, QI_WriteIniFile
return


; =========================================================
; ssok.ini 직접 저장
; - 여러 줄은 %0D%0A 형태로 저장
; - 다시 불러올 때 원래 줄바꿈으로 복원
; - 1~7번과 10~12번 문구는 저장, 8번 날짜처리, 9번 특수문자는 자동 기능
; =========================================================
QI_WriteIniFile:
    if (QIIni = "")
        Gosub, QI_Init

    ; QI 저장 시에도 F5QuickFiles 섹션을 지우지 않도록 통합 저장합니다.
    ; 기존 ssok.ini의 F5 한글 키워드가 깨져 있으면 기본 키워드로 자동 복구됩니다.
    if FileExist(QIIni)
        SSOK_ToolDynamicLabel := "SSOK_QF_LoadKeywords"
        if IsLabel(SSOK_ToolDynamicLabel)
            Gosub, %SSOK_ToolDynamicLabel%
    else
        SSOK_ToolDynamicLabel := "SSOK_QF_SetDefaults"
        if IsLabel(SSOK_ToolDynamicLabel)
            Gosub, %SSOK_ToolDynamicLabel%

    SSOK_Tool_SaveUnifiedIni()
return


; =========================================================
; 1~12번 빠른 입력 도우미 GUI
; =========================================================
QI_ShowGui:
    ; Win+F1 연속 입력/타이머가 GUI 생성 중 끼어들면 같은 v변수 컨트롤이
    ; 중복 생성될 수 있으므로 생성 구간은 한 번만 실행되게 보호합니다.
    if (QIQuickBuilding)
        return
    QIQuickBuilding := 1
    Critical, On

    Gui, QIQuick:Destroy
    ; Destroy 후 New로 완전히 새 GUI를 만들어 이전 컨트롤 연결을 남기지 않습니다.
    Gui, QIQuick:New, +AlwaysOnTop +ToolWindow +HwndQIQuickHwnd
    Gui, QIQuick:Color, F7FBFF
    Gui, QIQuick:Font, s9, Malgun Gothic

    ; 숫자키 선택을 받기 위한 초점용 숨은 버튼
    Gui, QIQuick:Add, Button, x660 y835 w1 h1 vQIFocusDummy gQI_DoNothing, .

    ; ---------------------------------------------------------
    ; 상단 타이틀 + 고정/해제
    ; - 기본값: 해제
    ; - 선택된 상태는 진한 파란색으로 표시
    ; ---------------------------------------------------------
    Gui, QIQuick:Font, s15 bold c005BAC, Malgun Gothic
    Gui, QIQuick:Add, Text, x15 y12 w465 h34 Center, 쏘옥 클립보드 for K-에듀파인

    ; 고정 / 해제
    ; 실제 버튼처럼 눌리는 PushLike Radio를 사용하여 클릭이 확실하게 동작하도록 함
    ; 선택된 쪽은 눌린 상태 + ● 표시로 진하게 구분
    Gui, QIQuick:Font, s9 bold c222222, Malgun Gothic
    Gui, QIQuick:Add, Radio, x495 y15 w72 h27 vQIPinOnChoice gQI_PinOn +0x1000 Group, 고정
    Gui, QIQuick:Add, Radio, x575 y15 w72 h27 vQIPinOffChoice gQI_PinOff +0x1000, 해제

    Gui, QIQuick:Font, s9 norm c000000, Malgun Gothic

    ; 1번
    Gui, QIQuick:Add, Text, x15 y55 w18 h24, 1.
    Gui, QIQuick:Add, Edit, x35 y50 w550 h45 vQIEdit1 +Multi +WantReturn, %QIText1%
    Gui, QIQuick:Add, Button, x595 y58 w70 h28 gQI_Input1, 저장&&입력

    ; 2번
    Gui, QIQuick:Add, Text, x15 y110 w18 h24, 2.
    Gui, QIQuick:Add, Edit, x35 y105 w550 h45 vQIEdit2 +Multi +WantReturn, %QIText2%
    Gui, QIQuick:Add, Button, x595 y113 w70 h28 gQI_Input2, 저장&&입력

    ; 3번
    Gui, QIQuick:Add, Text, x15 y165 w18 h24, 3.
    Gui, QIQuick:Add, Edit, x35 y160 w550 h45 vQIEdit3 +Multi +WantReturn, %QIText3%
    Gui, QIQuick:Add, Button, x595 y168 w70 h28 gQI_Input3, 저장&&입력

    ; 4번
    Gui, QIQuick:Add, Text, x15 y220 w18 h24, 4.
    Gui, QIQuick:Add, Edit, x35 y215 w550 h45 vQIEdit4 +Multi +WantReturn, %QIText4%
    Gui, QIQuick:Add, Button, x595 y223 w70 h28 gQI_Input4, 저장&&입력

    ; 5번
    Gui, QIQuick:Add, Text, x15 y275 w18 h24, 5.
    Gui, QIQuick:Add, Edit, x35 y270 w550 h45 vQIEdit5 +Multi +WantReturn, %QIText5%
    Gui, QIQuick:Add, Button, x595 y278 w70 h28 gQI_Input5, 저장&&입력

    ; 6번
    Gui, QIQuick:Add, Text, x15 y330 w18 h24, 6.
    Gui, QIQuick:Add, Edit, x35 y325 w550 h45 vQIEdit6 +Multi +WantReturn, %QIText6%
    Gui, QIQuick:Add, Button, x595 y333 w70 h28 gQI_Input6, 저장&&입력

    ; 7번
    Gui, QIQuick:Add, Text, x15 y385 w18 h24, 7.
    Gui, QIQuick:Add, Edit, x35 y380 w550 h45 vQIEdit7 +Multi +WantReturn, %QIText7%
    Gui, QIQuick:Add, Button, x595 y388 w70 h28 gQI_Input7, 저장&&입력

    ; 8번
    Gui, QIQuick:Add, Text, x15 y440 w18 h24, 8.
    Gui, QIQuick:Add, Edit, x35 y435 w550 h45 vQIEdit10 +Multi +WantReturn, %QIText10%
    Gui, QIQuick:Add, Button, x595 y443 w70 h28 gQI_Input10, 저장&&실행

    ; 9번
    Gui, QIQuick:Add, Text, x15 y490 w18 h24, 9.
    Gui, QIQuick:Add, Edit, x35 y485 w550 h45 vQIEdit11 +Multi +WantReturn, %QIText11%
    Gui, QIQuick:Add, Button, x595 y493 w70 h28 gQI_Input11, 저장&&입력

    ; 10번 - 상단은 날짜 기능, 하단은 학교주소/금액 기능 순서로 배치
    Gui, QIQuick:Add, Text, x15 y540 w18 h24 c003366, 10.
    Gui, QIQuick:Font, s9 norm c000000, Malgun Gothic

    ; 상단: 오늘부터 날짜 관련 기능 순서
    Gui, QIQuick:Add, Button, x35  y535 w70 h28 gQI_DateToday, 오늘
    Gui, QIQuick:Add, Button, x110 y535 w95 h28 gQI_DateThisWeek, 이번 월금
    Gui, QIQuick:Add, Button, x210 y535 w80 h28 gQI_DateAge, 만나이
    Gui, QIQuick:Add, Button, x295 y535 w70 h28 gQI_DateWeekday, 요일
    Gui, QIQuick:Add, Button, x370 y535 w95 h28 gQI_DateFormatToggle, 날짜 형식

    ; 하단: 학교주소 → 숫자-금액 → 원 → 천원 → 만원 → 백만원 → 억원
    ; 학교주소 - 메인 화면에 입력된 기관명을 바로 사용
    ; 나이스 학교정보 API에서 주소 / 전화 / 팩스 / 홈페이지를 찾아 현재 작업창에 입력
    Gui, QIQuick:Add, Button, x35  y569 w100 h28 gQI_SchoolAddressInput, 학교주소
    Gui, QIQuick:Add, Button, x140 y569 w90  h28 gQI_MoneyTextToggle, 숫자-금액
    Gui, QIQuick:Add, Button, x235 y569 w60  h28 gQI_MoneyUnitWon, 원
    Gui, QIQuick:Add, Button, x300 y569 w70  h28 gQI_MoneyUnitThousand, 천원
    Gui, QIQuick:Add, Button, x375 y569 w70  h28 gQI_MoneyUnitTenThousand, 만원
    Gui, QIQuick:Add, Button, x450 y569 w85  h28 gQI_MoneyUnitMillion, 백만원
    Gui, QIQuick:Add, Button, x540 y569 w70  h28 gQI_MoneyUnitHundredMillion, 억원

    ; 11번 특수문자 - □ ○ · ※를 맨 앞에 두고 나머지는 기존 순서 유지
    Gui, QIQuick:Add, Text, x15 y635 w18 h24 c003366, 11.
    QISymbolMap := StrSplit("□|○|·|※|√|☞|⇒|▷|▶|●|◎|■|▣|「|」|【|】|〔|〕|《|》|『|』|◇|◆|★|△|▲|▽|▼|←|↑|↓|↔|☎|Ⅰ|Ⅱ|Ⅲ|Ⅳ|Ⅴ|①|②|③|④|⑤|℃|㎜|㎝|㎞|㎡|㎤|㎟|㎏|㈜|÷|×", "|")
    Gui, QIQuick:Font, s8 norm c000000, Malgun Gothic
    Loop, % QISymbolMap.Length()
    {
        QISymbolIndex := A_Index
        QISymbol := QISymbolMap[QISymbolIndex]
        QISymbolCol := Mod(QISymbolIndex - 1, 19)
        QISymbolRow := Floor((QISymbolIndex - 1) / 19)
        QISymbolX := 35 + (QISymbolCol * 32)
        QISymbolY := 630 + (QISymbolRow * 20)
        QISymbolCtrl := "QIQuickSymbolBtn" . QISymbolIndex
        Gui, QIQuick:Add, Button, x%QISymbolX% y%QISymbolY% w30 h18 v%QISymbolCtrl% gQI_QuickSpecialPick, %QISymbol%
    }
    Gui, QIQuick:Font, s9 norm c000000, Malgun Gothic

    ; 12~15번 이미지 전용
    Gui, QIQuick:Font, s9 bold, Malgun Gothic

    QIImage12Preview := QI_GetImagePreviewPath(QIImage12, 12)
    QIImage13Preview := QI_GetImagePreviewPath(QIImage13, 13)
    QIImage14Preview := QI_GetImagePreviewPath(QIImage14, 14)
    QIImage15Preview := QI_GetImagePreviewPath(QIImage15, 15)

    ; 12번
    Gui, QIQuick:Add, Text, x15 y690 w20 h24, 12.
    Gui, QIQuick:Add, Button, x38 y688 w42 h24 gQI_SelectImage12, 변경
    Gui, QIQuick:Add, Button, x83 y688 w40 h24 gQI_SetImageURL12, URL
    Gui, QIQuick:Add, Picture, x15 y718 w150 h75 vQIImage12Ctrl gQI_PasteImage12 +Border, %QIImage12Preview%

    ; 13번
    Gui, QIQuick:Add, Text, x180 y690 w20 h24, 13.
    Gui, QIQuick:Add, Button, x203 y688 w42 h24 gQI_SelectImage13, 변경
    Gui, QIQuick:Add, Button, x248 y688 w40 h24 gQI_SetImageURL13, URL
    Gui, QIQuick:Add, Picture, x180 y718 w150 h75 vQIImage13Ctrl gQI_PasteImage13 +Border, %QIImage13Preview%

    ; 14번
    Gui, QIQuick:Add, Text, x345 y690 w20 h24, 14.
    Gui, QIQuick:Add, Button, x368 y688 w42 h24 gQI_SelectImage14, 변경
    Gui, QIQuick:Add, Button, x413 y688 w40 h24 gQI_SetImageURL14, URL
    Gui, QIQuick:Add, Picture, x345 y718 w150 h75 vQIImage14Ctrl gQI_PasteImage14 +Border, %QIImage14Preview%

    ; 15번
    Gui, QIQuick:Add, Text, x510 y690 w20 h24, 15.
    Gui, QIQuick:Add, Button, x533 y688 w42 h24 gQI_SelectImage15, 변경
    Gui, QIQuick:Add, Button, x578 y688 w40 h24 gQI_SetImageURL15, URL
    Gui, QIQuick:Add, Picture, x510 y718 w150 h75 vQIImage15Ctrl gQI_PasteImage15 +Border, %QIImage15Preview%

    Gui, QIQuick:Font, s8 norm c999999, Malgun Gothic
    Gui, QIQuick:Add, Text, x15 y810 w315 h20, 저장파일: %QIIni%
    Gui, QIQuick:Add, Text, x345 y810 w315 h20 Right, 저작권: 세종특별자치시교육청 주무관 이명호

    ; 기존 960px에서 약 30% 축소
    SSOK_Tool_GetSidebarAttachedGuiPos(680, 845, QIQuickX, QIQuickY)
    Gui, QIQuick:Show, x%QIQuickX% y%QIQuickY% w680 h845, 쏘옥 빠른 입력 도우미

    Gosub, QI_UpdatePinButtons

    ; 처음 창이 열리면 입력칸이 아니라 초점용 버튼에 포커스
    GuiControl, QIQuick:Focus, QIFocusDummy

    ; URL 미리보기는 창을 먼저 띄운 후 비동기로 로드합니다.
    Gosub, QI_StartPreviewLoad

    QIQuickBuilding := 0
    Critical, Off
return


QI_PinOn:
    QIPinMode := 1
    Gosub, QI_UpdatePinButtons
return


QI_PinOff:
    QIPinMode := 0
    Gosub, QI_UpdatePinButtons
return


QI_UpdatePinButtons:
    if (QIPinMode)
    {
        GuiControl, QIQuick:, QIPinOnChoice, 1
        GuiControl, QIQuick:, QIPinOffChoice, 0
        GuiControl, QIQuick:, QIPinOnChoice, ● 고정
        GuiControl, QIQuick:, QIPinOffChoice, 해제
    }
    else
    {
        GuiControl, QIQuick:, QIPinOnChoice, 0
        GuiControl, QIQuick:, QIPinOffChoice, 1
        GuiControl, QIQuick:, QIPinOnChoice, 고정
        GuiControl, QIQuick:, QIPinOffChoice, ● 해제
    }
return

; =========================================================
; 아무 동작 안 하는 초점용 버튼
; =========================================================
QI_StartPreviewLoad:
    SetTimer, QI_LoadUrlPreviews, 150
return

QI_LoadUrlPreviews:
    QIPreviewPending := QI_LoadOneUrlPreview(12)
    QIPreviewPending += QI_LoadOneUrlPreview(13)
    QIPreviewPending += QI_LoadOneUrlPreview(14)
    QIPreviewPending += QI_LoadOneUrlPreview(15)
    if (!QIPreviewPending)
        SetTimer, QI_LoadUrlPreviews, Off
return

QI_LoadOneUrlPreview(slot)
{
    static jobs := {}, attempted := {}
    global QIQuickHwnd
    imageValue := QI_GetImageValue(slot)
    if (jobs.HasKey(slot))
    {
        job := jobs[slot]
        Process, Exist, % job.pid
        if (ErrorLevel)
        {
            if (A_TickCount - job.started > 30000)
                Process, Close, % job.pid
            else
                return 1
        }
        FileDelete, % job.input
        jobs.Delete(slot)
        if (imageValue = job.url)
        {
            if FileExist(job.cache)
            {
                ctrlName := "QIImage" . slot . "Ctrl"
                GuiControl, QIQuick:, %ctrlName%, % "*w150 *h75 " . job.cache
            }
            return
        }
    }
    if (!RegExMatch(imageValue, "i)^https?://"))
        return
    cachePath := QI_GetPreviewCachePath(imageValue, slot)
    if FileExist(cachePath)
        return
    key := QIQuickHwnd . "|" . slot . "|" . imageValue
    if (attempted.HasKey(key))
        return
    attempted[key] := true
    worker := A_ScriptDir . "\tools\qi_url_preview.ahk"
    runtime := A_IsCompiled ? A_ScriptDir . "\AutoHotkeyU64.exe" : A_AhkPath
    if (!FileExist(worker) || !FileExist(runtime))
        return
    inputPath := A_Temp . "\SSOK_QI_JOB_" . DllCall("GetCurrentProcessId") . "_" . slot . "_" . A_TickCount . ".ini"
    IniWrite, %imageValue%, %inputPath%, Preview, URL
    IniWrite, %slot%, %inputPath%, Preview, Slot
    cmd := """" . runtime . """ /ErrorStdOut """ . worker . """ """ . inputPath . """"
    Run, %cmd%,, Hide UseErrorLevel, pid
    if (ErrorLevel)
    {
        FileDelete, %inputPath%
        return
    }
    jobs[slot] := {pid: pid, started: A_TickCount, input: inputPath, url: imageValue, cache: cachePath}
    return 1
}

QI_DoNothing:
return


; =========================================================
; GUI 입력칸 내용을 변수에 담고 ssok.ini에 저장
; 1~7번과 10~12번만 저장, 8번/9번은 자동 기능
; =========================================================
QI_SaveFromGui:
    if (QIIni = "")
        Gosub, QI_Init

    Gui, QIQuick:Submit, NoHide

    QIText1 := QIEdit1
    QIText2 := QIEdit2
    QIText3 := QIEdit3
    QIText4 := QIEdit4
    QIText5 := QIEdit5
    QIText6 := QIEdit6
    QIText7 := QIEdit7
    QIText10 := QIEdit10
    QIText11 := QIEdit11
    QIText12 := QIEdit12

    Gosub, QI_WriteIniFile
return


; =========================================================
; 선택창이 떠 있을 때 숫자키 1~9로 입력
; 단, 문구 수정칸 안에서는 숫자를 그대로 입력
; =========================================================
#IfWinActive, 쏘옥 빠른 입력 도우미

$1::
    QINumber := "1"
    Gosub, QI_NumberPressed
return

$2::
    QINumber := "2"
    Gosub, QI_NumberPressed
return

$3::
    QINumber := "3"
    Gosub, QI_NumberPressed
return

$4::
    QINumber := "4"
    Gosub, QI_NumberPressed
return

$5::
    QINumber := "5"
    Gosub, QI_NumberPressed
return

$6::
    QINumber := "6"
    Gosub, QI_NumberPressed
return

$7::
    QINumber := "7"
    Gosub, QI_NumberPressed
return

$8::
    QINumber := "8"
    Gosub, QI_NumberPressed
return

$9::
    QINumber := "9"
    Gosub, QI_NumberPressed
return

$Numpad1::
    QINumber := "1"
    Gosub, QI_NumberPressed
return

$Numpad2::
    QINumber := "2"
    Gosub, QI_NumberPressed
return

$Numpad3::
    QINumber := "3"
    Gosub, QI_NumberPressed
return

$Numpad4::
    QINumber := "4"
    Gosub, QI_NumberPressed
return

$Numpad5::
    QINumber := "5"
    Gosub, QI_NumberPressed
return

$Numpad6::
    QINumber := "6"
    Gosub, QI_NumberPressed
return

$Numpad7::
    QINumber := "7"
    Gosub, QI_NumberPressed
return

$Numpad8::
    QINumber := "8"
    Gosub, QI_NumberPressed
return

$Numpad9::
    QINumber := "9"
    Gosub, QI_NumberPressed
return

#IfWinActive


; =========================================================
; 숫자키를 눌렀을 때 처리
; =========================================================
QI_NumberPressed:
    ControlGetFocus, QIFocusedControl, A

    ; 입력칸을 직접 수정 중이면 숫자는 그대로 입력
    if RegExMatch(QIFocusedControl, "^Edit")
    {
        SendInput, %QINumber%
        return
    }

    if (QINumber = "1")
        Gosub, QI_Input1
    else if (QINumber = "2")
        Gosub, QI_Input2
    else if (QINumber = "3")
        Gosub, QI_Input3
    else if (QINumber = "4")
        Gosub, QI_Input4
    else if (QINumber = "5")
        Gosub, QI_Input5
    else if (QINumber = "6")
        Gosub, QI_Input6
    else if (QINumber = "7")
        Gosub, QI_Input7
    else if (QINumber = "8")
        Gosub, QI_Input10
    else if (QINumber = "9")
        Gosub, QI_Input11
return


; =========================================================
; 1~7번, 10~12번 저장 && 입력
; =========================================================
QI_Input1:
    if (QIPinMode)
        GuiControlGet, QIInputText, QIQuick:, QIEdit1
    else
    {
        Gosub, QI_SaveFromGui
        QIInputText := QIText1
    }
    Gosub, QI_PasteText
return

QI_Input2:
    if (QIPinMode)
        GuiControlGet, QIInputText, QIQuick:, QIEdit2
    else
    {
        Gosub, QI_SaveFromGui
        QIInputText := QIText2
    }
    Gosub, QI_PasteText
return

QI_Input3:
    if (QIPinMode)
        GuiControlGet, QIInputText, QIQuick:, QIEdit3
    else
    {
        Gosub, QI_SaveFromGui
        QIInputText := QIText3
    }
    Gosub, QI_PasteText
return

QI_Input4:
    if (QIPinMode)
        GuiControlGet, QIInputText, QIQuick:, QIEdit4
    else
    {
        Gosub, QI_SaveFromGui
        QIInputText := QIText4
    }
    Gosub, QI_PasteText
return

QI_Input5:
    if (QIPinMode)
        GuiControlGet, QIInputText, QIQuick:, QIEdit5
    else
    {
        Gosub, QI_SaveFromGui
        QIInputText := QIText5
    }
    Gosub, QI_PasteText
return


; =========================================================
; 11번 앞쪽 특수키 4개 바로 입력
; =========================================================
QI_QuickSpecialBox:
    QIInputText := "□"
    Gosub, QI_PasteText
return

QI_QuickSpecialCircle:
    QIInputText := "○"
    Gosub, QI_PasteText
return

QI_QuickSpecialDot:
    QIInputText := "·"
    Gosub, QI_PasteText
return

QI_QuickSpecialMark:
    QIInputText := "※"
    Gosub, QI_PasteText
return


; =========================================================
; 10번 숫자-금액 토글
; - 1회: 금12,232원(금일만이천이백삼십이원)
; - 다시 누름: 12,232원
; - 다시 누름: 한글 금액을 다시 붙임
; =========================================================
QI_MoneyTextToggle:
    QI_ToggleSelectedMoneyText()
return

QI_ToggleSelectedMoneyText()
{
    global QILastTargetHwnd, QIPinMode

    oldClip := ClipboardAll
    selectedText := ""

    if (QILastTargetHwnd != "")
    {
        WinActivate, ahk_id %QILastTargetHwnd%
        WinWaitActive, ahk_id %QILastTargetHwnd%,, 0.6
        Sleep, 80
    }

    if (!SSOK_Tool_CopyClipboardText(selectedText, 0.4, 2))
    {
        Clipboard := oldClip
        ToolTip, 변환할 금액을 먼저 블록 지정해주세요.
        SetTimer, QI_RemoveToolTip, -1500
        QI_RestorePinnedGuiFocus()
        return false
    }

    selectedText := Trim(selectedText, " `t`r`n")
    if (selectedText = "")
    {
        Clipboard := oldClip
        ToolTip, 변환할 금액을 먼저 블록 지정해주세요.
        SetTimer, QI_RemoveToolTip, -1500
        QI_RestorePinnedGuiFocus()
        return false
    }

    ; 이미 한글 금액이 붙어 있으면 숫자 금액만 남깁니다.
    hasKoreanMoney := RegExMatch(selectedText, "\(\s*금[^)]*원\s*\)")

    if (RegExMatch(selectedText, "([0-9][0-9,]*)\s*원", m))
    {
        rawNum := StrReplace(m1, ",", "")
        amountWon := rawNum + 0
        parseOK := true
    }
    else
        amountWon := QI_ParseMoneyTextToWon(selectedText, parseOK)

    if (!parseOK)
    {
        Clipboard := oldClip
        ToolTip, 선택한 금액을 인식하지 못했습니다.
        SetTimer, QI_RemoveToolTip, -1700
        QI_RestorePinnedGuiFocus()
        return false
    }

    absWon := Abs(Round(amountWon))
    rawNumber := Format("{:.0f}", absWon)
    formattedNum := SSOK_CalcAddCommas(rawNumber)
    if (amountWon < 0)
        formattedNum := "-" . formattedNum

    if (hasKoreanMoney)
        convertedText := formattedNum . "원"
    else
    {
        resultHan := QI_NumToKoreanMoney(rawNumber)
        if (amountWon < 0)
            resultHan := "마이너스" . resultHan
        convertedText := "금" . formattedNum . "원(금" . resultHan . "원)"
    }

    if (!QIPinMode)
        Gui, QIQuick:Destroy

    if (QILastTargetHwnd != "")
    {
        WinActivate, ahk_id %QILastTargetHwnd%
        WinWaitActive, ahk_id %QILastTargetHwnd%,, 0.6
        Sleep, 60
    }

    if (!SSOK_Tool_SetClipboardTextWithWait(convertedText, 0.7, 3))
    {
        Clipboard := oldClip
        QI_RestorePinnedGuiFocus()
        return false
    }

    Send, ^v
    Sleep, 120
    Clipboard := oldClip
    QI_RestorePinnedGuiFocus()
    return true
}

QI_NumToKoreanMoney(num)
{
    digits := ["", "일", "이", "삼", "사", "오", "육", "칠", "팔", "구"]
    smallUnits := ["", "십", "백", "천"]
    largeUnits := ["", "만", "억", "조", "경"]

    num := RegExReplace(num, "[^0-9]", "")
    num := RegExReplace(num, "^0+")
    if (num = "")
        return "영"

    result := ""
    len := StrLen(num)
    groupCount := Ceil(len / 4)

    Loop, %groupCount%
    {
        groupIndex := A_Index - 1
        endPos := len - (groupIndex * 4)
        startPos := endPos - 3
        if (startPos < 1)
            startPos := 1
        groupText := SubStr(num, startPos, endPos - startPos + 1)
        groupResult := ""
        groupLen := StrLen(groupText)

        Loop, %groupLen%
        {
            p := A_Index
            d := SubStr(groupText, p, 1) + 0
            if (d = 0)
                continue
            unitIndex := groupLen - p
            groupResult .= digits[d + 1] . smallUnits[unitIndex + 1]
        }

        if (groupResult != "")
            result := groupResult . largeUnits[groupIndex + 1] . result
    }

    return result
}


; =========================================================
; 10번 금액 단위 변환
; - 선택한 금액의 쉼표 위치가 잘못되어 있어도 숫자를 복원
; - 1백만원 / 1천만원 / 1억원 등 한글 단위 입력도 원 단위로 해석
; - 선택한 버튼 단위 미만은 절사
; =========================================================
QI_MoneyUnitWon:
    QI_ConvertSelectedMoneyUnit("원")
return

QI_MoneyUnitThousand:
    QI_ConvertSelectedMoneyUnit("천원")
return

QI_MoneyUnitTenThousand:
    QI_ConvertSelectedMoneyUnit("만원")
return

QI_MoneyUnitMillion:
    QI_ConvertSelectedMoneyUnit("백만원")
return

QI_MoneyUnitHundredMillion:
    QI_ConvertSelectedMoneyUnit("억원")
return

QI_ConvertSelectedMoneyUnit(targetUnit)
{
    global QILastTargetHwnd, QIPinMode

    oldClip := ClipboardAll
    selectedText := ""

    if (QILastTargetHwnd != "")
    {
        WinActivate, ahk_id %QILastTargetHwnd%
        WinWaitActive, ahk_id %QILastTargetHwnd%,, 0.6
        Sleep, 80
    }

    if (!SSOK_Tool_CopyClipboardText(selectedText, 0.4, 2))
    {
        Clipboard := oldClip
        ToolTip, 변환할 금액을 먼저 블록 지정해주세요.
        SetTimer, QI_RemoveToolTip, -1500
        QI_RestorePinnedGuiFocus()
        return false
    }

    selectedText := Trim(selectedText, " `t`r`n")
    if (selectedText = "")
    {
        Clipboard := oldClip
        ToolTip, 변환할 금액을 먼저 블록 지정해주세요.
        SetTimer, QI_RemoveToolTip, -1500
        QI_RestorePinnedGuiFocus()
        return false
    }

    amountWon := QI_ParseMoneyTextToWon(selectedText, parseOK)
    if (!parseOK)
    {
        Clipboard := oldClip
        ToolTip, 선택한 금액을 인식하지 못했습니다.
        SetTimer, QI_RemoveToolTip, -1700
        QI_RestorePinnedGuiFocus()
        return false
    }

    convertedText := QI_FormatMoneyUnit(amountWon, targetUnit)
    if (convertedText = "")
    {
        Clipboard := oldClip
        QI_RestorePinnedGuiFocus()
        return false
    }

    if (!QIPinMode)
        Gui, QIQuick:Destroy

    if (QILastTargetHwnd != "")
    {
        WinActivate, ahk_id %QILastTargetHwnd%
        WinWaitActive, ahk_id %QILastTargetHwnd%,, 0.6
        Sleep, 60
    }

    if (!SSOK_Tool_SetClipboardTextWithWait(convertedText, 0.7, 3))
    {
        Clipboard := oldClip
        ToolTip, 변환한 금액을 클립보드에 담지 못했습니다.
        SetTimer, QI_RemoveToolTip, -1500
        QI_RestorePinnedGuiFocus()
        return false
    }

    Send, ^v
    Sleep, 120
    Clipboard := oldClip
    QI_RestorePinnedGuiFocus()
    return true
}

QI_ParseMoneyTextToWon(text, ByRef ok)
{
    ok := false
    s := Trim(text, " `t`r`n")

    ; 잘못 찍힌 쉼표는 위치와 관계없이 모두 제거합니다.
    s := StrReplace(s, ",", "")
    s := StrReplace(s, " ", "")
    s := StrReplace(s, "`t", "")
    s := RegExReplace(s, "^금")
    s := RegExReplace(s, "원정$")
    s := StrReplace(s, "원", "")

    if (s = "")
        return 0

    sign := 1
    if (SubStr(s, 1, 1) = "-")
    {
        sign := -1
        s := SubStr(s, 2)
    }

    if (s = "")
        return 0

    total := 0
    pos := 1
    len := StrLen(s)

    while (pos <= len)
    {
        part := SubStr(s, pos)
        if (!RegExMatch(part, "^([0-9]+(?:\.[0-9]+)?)(억|천만|백만|십만|만|천|백|십)?", m))
            return 0

        token := m
        number := m1 + 0
        unit := m2

        if (unit = "억")
            multiplier := 100000000
        else if (unit = "천만")
            multiplier := 10000000
        else if (unit = "백만")
            multiplier := 1000000
        else if (unit = "십만")
            multiplier := 100000
        else if (unit = "만")
            multiplier := 10000
        else if (unit = "천")
            multiplier := 1000
        else if (unit = "백")
            multiplier := 100
        else if (unit = "십")
            multiplier := 10
        else
            multiplier := 1

        total += number * multiplier
        pos += StrLen(token)
    }

    total *= sign
    ok := true
    return Round(total)
}

QI_FormatMoneyUnit(amountWon, targetUnit)
{
    if (targetUnit = "원")
        divisor := 1
    else if (targetUnit = "천원")
        divisor := 1000
    else if (targetUnit = "만원")
        divisor := 10000
    else if (targetUnit = "백만원")
        divisor := 1000000
    else if (targetUnit = "억원")
        divisor := 100000000
    else
        return ""

    if (amountWon >= 0)
        converted := Floor(amountWon / divisor)
    else
        converted := Ceil(amountWon / divisor)

    convertedText := Format("{:.0f}", converted)
    return SSOK_CalcAddCommas(convertedText) . targetUnit
}


QI_SchoolAddressInput:
    ; 메인 화면의 기관명을 그대로 사용합니다.
    if IsFunc("SSOK_GetOrgName")
        QISchoolQuery := Trim(Func("SSOK_GetOrgName").Call())
    else
    {
        IniRead, QISchoolQuery, %QIIni%, MajorTodos, OrgName,
        QISchoolQuery := Trim(QISchoolQuery)
    }

    if (QISchoolQuery = "")
    {
        ToolTip, 메인 화면에 기관명이 입력되어 있지 않습니다.
        SetTimer, QI_RemoveToolTip, -1500
        return
    }

    QIInputText := QI_GetSchoolContactText(QISchoolQuery)
    if (QIInputText = "")
        return

    Gosub, QI_PasteText
return


QI_GetSchoolContactText(query)
{
    q := Trim(query)
    if (q = "")
        return ""

    ; 메인 SSOK의 [교육정보 - 학교정보]와 동일한 나이스 schoolInfo API/파서를 사용
    if (!IsFunc("SSOK_EDU_GetApiKey") || !IsFunc("SSOK_EDU_BuildUrl")
        || !IsFunc("SSOK_EDU_HttpGet") || !IsFunc("SSOK_EDU_ParseSchools"))
    {
        MsgBox, 48, SSOK 학교정보, SSOK 본체의 [교육정보 - 학교정보] 기능을 찾을 수 없습니다.
        return ""
    }

    fnKey := Func("SSOK_EDU_GetApiKey")
    fnBuild := Func("SSOK_EDU_BuildUrl")
    fnHttp := Func("SSOK_EDU_HttpGet")
    fnParse := Func("SSOK_EDU_ParseSchools")

    apiKey := fnKey.Call()
    params := Object("SCHUL_NM", q)
    url := fnBuild.Call("schoolInfo", params, 100, apiKey)
    resp := fnHttp.Call(url)

    if (!IsObject(resp) || !resp.ok)
    {
        MsgBox, 48, SSOK 학교정보, 나이스 교육정보 OPEN API에 연결하지 못했습니다.`n`n인터넷 연결을 확인해 주세요.
        return ""
    }

    results := fnParse.Call(resp.text)
    if (!IsObject(results) || results.Length() < 1)
    {
        MsgBox, 48, SSOK 학교정보, 입력한 기관명으로 학교정보를 찾지 못했습니다.`n`n기관명: %q%
        return ""
    }

    exact := []
    for _, schoolItem in results
    {
        if (Trim(schoolItem.schoolName) = q)
            exact.Push(schoolItem)
    }

    if (exact.Length() = 1)
        school := exact[1]
    else if (exact.Length() > 1)
    {
        MsgBox, 48, SSOK 학교정보, 같은 이름의 학교가 여러 곳입니다.`n정확한 기관명을 입력해 주세요.`n`n기관명: %q%
        return ""
    }
    else if (results.Length() = 1)
        school := results[1]
    else
    {
        MsgBox, 48, SSOK 학교정보, 비슷한 학교가 여러 곳 검색되었습니다.`n정확한 기관명을 입력해 주세요.`n`n기관명: %q%
        return ""
    }

    address := Trim(school.address)
    detail := Trim(school.addressDetail)
    if (detail != "")
        address .= (address = "" ? "" : " ") . detail

    return "주소 : " . address
        . "`r`n전화 : " . Trim(school.tel)
        . "`r`n팩스 : " . Trim(school.fax)
        . "`r`n홈페이지 : " . Trim(school.homepage)
}

QI_Input6:
    if (QIPinMode)
        GuiControlGet, QIInputText, QIQuick:, QIEdit6
    else
    {
        Gosub, QI_SaveFromGui
        QIInputText := QIText6
    }
    Gosub, QI_PasteText
return


; =========================================================
; 7번 저장 && 입력
; =========================================================
QI_Input7:
    if (QIPinMode)
        GuiControlGet, QIInputText, QIQuick:, QIEdit7
    else
    {
        Gosub, QI_SaveFromGui
        QIInputText := QIText7
    }
    Gosub, QI_PasteText
return

QI_Input10:
    if (QIPinMode)
        GuiControlGet, QIInputText, QIQuick:, QIEdit10
    else
    {
        Gosub, QI_SaveFromGui
        QIInputText := QIText10
    }
    Gosub, QI_PasteText
return

QI_Input11:
    if (QIPinMode)
        GuiControlGet, QIInputText, QIQuick:, QIEdit11
    else
    {
        Gosub, QI_SaveFromGui
        QIInputText := QIText11
    }
    Gosub, QI_PasteText
return

QI_Input12:
    ; 기존 12번 문구 입력 루틴은 새 12번 이미지 기능으로 대체되었습니다.
    Gosub, QI_SelectImage12
return


; =========================================================
; 12~14번 이미지 저장/붙여넣기
; - 설정: 이미지 파일 또는 이미지 URL을 선택/입력
; - 원본 파일은 복사하지 않고 파일 경로 또는 URL만 기존 ssok.ini에 저장
; - URL 미리보기/붙여넣기는 임시파일만 사용하고 작업 후 삭제
; =========================================================
QI_SelectImage12:
    QI_SelectImageSlot(12)
return

QI_SelectImage13:
    QI_SelectImageSlot(13)
return

QI_SelectImage14:
    QI_SelectImageSlot(14)
return

QI_SelectImage15:
    QI_SelectImageSlot(15)
return

QI_SelectImageSlot(slot)
{
    global QIImage12, QIImage13, QIImage14, QIImage15, QIImageIni, QIIni

    ; Win+F1 창은 항상 위에 있으므로 파일 선택창을 가릴 수 있습니다.
    ; 선택하는 동안만 QIQuick을 숨겨 시스템 파일 선택창이 확실히 앞에 나오게 합니다.
    Gui, QIQuick:Hide
    FileSelectFile, QISelectedImage, 3,, 이미지 선택, 이미지 파일 (*.png;*.jpg;*.jpeg;*.bmp;*.gif;*.tif;*.tiff)

    if ErrorLevel
    {
        Gosub, QI_ShowGui
        return
    }

    if (slot = 12)
        QIImage12 := QISelectedImage
    else if (slot = 13)
        QIImage13 := QISelectedImage
    else if (slot = 14)
        QIImage14 := QISelectedImage
    else
        QIImage15 := QISelectedImage

    QIImageIni := QIIni
    QI_SaveImageSettings()
    Gosub, QI_ShowGui
}

QI_SetImageURL12:
    QI_SetImageURLSlot(12)
return

QI_SetImageURL13:
    QI_SetImageURLSlot(13)
return

QI_SetImageURL14:
    QI_SetImageURLSlot(14)
return

QI_SetImageURL15:
    QI_SetImageURLSlot(15)
return

QI_SetImageURLSlot(slot)
{
    global QIImage12, QIImage13, QIImage14, QIImage15, QIImageIni, QIIni

    currentValue := QI_GetImageValue(slot)

    ; Win+F1 창은 항상 위에 있으므로 URL 입력창을 가릴 수 있습니다.
    ; 입력하는 동안만 QIQuick을 숨겨 URL 입력창이 확실히 앞에 나오게 합니다.
    Gui, QIQuick:Hide
    InputBox, QIImageURL, 이미지 URL 설정, 직접 이미지 URL을 입력하세요.`n예: https://example.com/image.png,,,,,,,,%currentValue%

    if ErrorLevel
    {
        Gosub, QI_ShowGui
        return
    }

    imageValue := Trim(QIImageURL)
    if (imageValue = "")
    {
        Gosub, QI_ShowGui
        return
    }

    if !RegExMatch(imageValue, "i)^https?://")
    {
        MsgBox, 48, 이미지 URL, http:// 또는 https:// 로 시작하는 이미지 URL을 입력하세요.
        Gosub, QI_ShowGui
        return
    }

    if (slot = 12)
        QIImage12 := imageValue
    else if (slot = 13)
        QIImage13 := imageValue
    else if (slot = 14)
        QIImage14 := imageValue
    else
        QIImage15 := imageValue

    QIImageIni := QIIni
    QI_SaveImageSettings()
    Gosub, QI_ShowGui
}


QI_LoadImageSettings()
{
    global QIIni, QIImage12, QIImage13, QIImage14, QIImage15, QIImageIni, QI_DefaultImage12, QI_DefaultImage13, QI_DefaultImage14, QI_DefaultImage15

    if (QIIni = "")
        return

    QIImageIni := QIIni
    IniRead, loaded12, %QIIni%, QuickImages, Image12,
    IniRead, loaded13, %QIIni%, QuickImages, Image13,
    IniRead, loaded14, %QIIni%, QuickImages, Image14
    IniRead, loaded15, %QIIni%, QuickImages, Image15

    if (loaded12 = "ERROR")
        loaded12 := ""
    if (loaded13 = "ERROR")
        loaded13 := ""
    if (loaded14 = "ERROR")
        loaded14 := ""
    if (loaded15 = "ERROR")
        loaded15 := ""

    ; INI 값이 없을 때만 AHK에 내장된 기본 링크를 사용합니다.
    if (loaded12 = "")
        loaded12 := QI_DefaultImage12
    if (loaded13 = "")
        loaded13 := QI_DefaultImage13
    if (loaded14 = "")
        loaded14 := QI_DefaultImage14
    if (loaded15 = "")
        loaded15 := QI_DefaultImage15

    QIImage12 := loaded12
    QIImage13 := loaded13
    QIImage14 := loaded14
    QIImage15 := loaded15
}


QI_SaveImageSettings()
{
    global QIIni, QIImage12, QIImage13, QIImage14, QIImage15

    if (QIIni = "")
        return

    ; 이미지 파일 자체는 저장하지 않고 경로/URL 문자열만 저장합니다.
    IniWrite, % QIImage12, %QIIni%, QuickImages, Image12
    IniWrite, % QIImage13, %QIIni%, QuickImages, Image13
    IniWrite, % QIImage14, %QIIni%, QuickImages, Image14
    IniWrite, % QIImage15, %QIIni%, QuickImages, Image15
}


QI_GetImageValue(slot)
{
    global QIImage12, QIImage13, QIImage14, QIImage15

    if (slot = 12)
        return QIImage12
    else if (slot = 13)
        return QIImage13
    else if (slot = 14)
        return QIImage14
    return QIImage15
}


QI_PasteImage12:
    QI_PasteImageSlot(12)
return

QI_PasteImage13:
    QI_PasteImageSlot(13)
return

QI_PasteImage14:
    QI_PasteImageSlot(14)
return

QI_PasteImage15:
    QI_PasteImageSlot(15)
return

QI_PasteImageSlot(slot)
{
    global QIImage12, QIImage13, QIImage14, QIImage15, QILastTargetHwnd, QIPinMode, QIQuickHwnd

    imageValue := QI_GetImageValue(slot)
    if (imageValue = "")
    {
        QI_SelectImageSlot(slot)
        return
    }

    tempImage := ""
    if (RegExMatch(imageValue, "i)^https?://"))
    {
        ; URL 원본 확장자를 보존한 뒤 WebP/SVG는 PNG로 변환합니다.
        ext := QI_GetImageUrlExtension(imageValue)
        if (ext = "")
            ext := "img"

        tempRaw := A_Temp . "\SSOK_QI_URL_" . slot . "_" . A_TickCount . "." . ext
        FileDelete, %tempRaw%
        UrlDownloadToFile, %imageValue%, %tempRaw%
        if ErrorLevel || !FileExist(tempRaw)
        {
            ToolTip, 이미지 URL을 불러오지 못했습니다.
            SetTimer, QI_RemoveToolTip, -1800
            return
        }

        tempImage := tempRaw
        if (ext = "png")
        {
            tempImage := A_Temp . "\SSOK_QI_URL_" . slot . "_" . A_TickCount . "_converted.png"
            FileDelete, %tempImage%
            if (!QI_ConvertPngToWhiteBackground(tempRaw, tempImage))
            {
                FileDelete, %tempRaw%
                ToolTip, PNG 이미지를 변환하지 못했습니다.
                SetTimer, QI_RemoveToolTip, -1800
                return
            }
        }
        else if (ext = "webp" || ext = "svg" || ext = "jpg" || ext = "gif" || ext = "bmp")
        {
            tempImage := A_Temp . "\SSOK_QI_URL_" . slot . "_" . A_TickCount . "_converted.png"
            FileDelete, %tempImage%
            if (!QI_ConvertWebImageToPng(tempRaw, tempImage))
            {
                FileDelete, %tempRaw%
                ToolTip, 이미지 변환에 실패했습니다.
                SetTimer, QI_RemoveToolTip, -1800
                return
            }
        }
        pastePath := tempImage
    }
    else
    {
        if !FileExist(imageValue)
        {
            QI_SelectImageSlot(slot)
            return
        }
        pastePath := imageValue
    }

    ; 대상 창을 기억합니다.
    ; 해제 상태에서는 기존처럼 창을 닫고, 고정 상태에서는 유지합니다.
    targetHwnd := QILastTargetHwnd
    if (!QIPinMode)
        Gui, QIQuick:Destroy

    if (targetHwnd != "")
    {
        WinActivate, ahk_id %targetHwnd%
        WinWaitActive, ahk_id %targetHwnd%,, 1.5
        Sleep, 200
    }

    if (!QI_SetClipboardImage(pastePath))
    {
        if (tempImage != "")
            FileDelete, %tempImage%
        if (tempRaw != "" && tempRaw != tempImage)
            FileDelete, %tempRaw%
        ToolTip, 이미지 클립보드 생성에 실패했습니다.
        SetTimer, QI_RemoveToolTip, -1500
        QI_RestorePinnedGuiFocus()
        return
    }

    Sleep, 120
    SendInput, ^v
    Sleep, 350

    if (tempImage != "")
        FileDelete, %tempImage%

    QI_RestorePinnedGuiFocus()
}


QI_GetImagePreviewPath(imageValue, slot)
{
    if (imageValue = "")
        return ""

    ; 로컬 파일은 즉시 사용합니다.
    if FileExist(imageValue)
    {
        if (QI_IsWebImageConvertRequired(imageValue))
            return ""
        return imageValue
    }

    ; URL은 캐시가 있을 때만 즉시 표시합니다.
    ; 최초 다운로드는 QI_StartPreviewLoad에서 창을 띄운 후 처리합니다.
    if (RegExMatch(imageValue, "i)^https?://"))
    {
        cachePath := QI_GetPreviewCachePath(imageValue, slot)
        if FileExist(cachePath)
            return cachePath
    }

    return ""
}

QI_GetPreviewCachePath(imageValue, slot)
{
    ; URL별 미리보기 캐시 파일 경로를 계산합니다.
    ; Win+F1을 띄울 때 실제 다운로드는 하지 않습니다.
    hash := 0
    Loop, Parse, imageValue
    {
        hash := Mod((hash * 31) + Asc(A_LoopField), 2147483647)
    }
    return A_Temp . "\SSOK_QI_URLCACHE_" . slot . "_" . hash . ".png"
}


QI_GetImageUrlExtension(url)
{
    url := RegExReplace(url, "[?#].*$")
    SplitPath, url, , , ext
    ext := LTrim(ext, ".")
    StringLower, ext, ext

    if (ext = "jpeg")
        ext := "jpg"

    if (ext = "png" || ext = "jpg" || ext = "gif" || ext = "bmp" || ext = "webp" || ext = "svg")
        return ext

    return ""
}


QI_IsWebImageConvertRequired(path)
{
    SplitPath, path, , , ext
    StringLower, ext, ext
    return (ext = "webp" || ext = "svg")
}


QI_ConvertPngToWhiteBackground(sourcePath, outputPath)
{
    if (!FileExist(sourcePath))
        return false

    psPath := A_Temp . "\SSOK_QI_PngWhite_" . A_TickCount . ".ps1"
    src := StrReplace(sourcePath, "'", "''")
    dst := StrReplace(outputPath, "'", "''")

    ps =
    (
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase
$src = '%src%'
$dst = '%dst%'
try {
    $fs = [System.IO.File]::OpenRead($src)
    $decoder = New-Object System.Windows.Media.Imaging.PngBitmapDecoder($fs, [System.Windows.Media.Imaging.BitmapCreateOptions]::PreservePixelFormat, [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad)
    $fs.Close()
    $bmp = $decoder.Frames[0]

    $w = $bmp.PixelWidth
    $h = $bmp.PixelHeight

    $canvas = New-Object System.Windows.Media.Imaging.RenderTargetBitmap($w, $h, 96, 96, [System.Windows.Media.PixelFormats]::Pbgra32)
    $dv = New-Object System.Windows.Media.DrawingVisual
    $dc = $dv.RenderOpen()
    $dc.DrawRectangle([System.Windows.Media.Brushes]::White, $null, (New-Object System.Windows.Rect(0,0,$w,$h)))
    $dc.DrawImage($bmp, (New-Object System.Windows.Rect(0,0,$w,$h)))
    $dc.Close()
    $canvas.Render($dv)

    $out = New-Object System.IO.FileStream($dst, [System.IO.FileMode]::Create)
    $enc = New-Object System.Windows.Media.Imaging.PngBitmapEncoder
    $enc.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($canvas))
    $enc.Save($out)
    $out.Close()
    exit 0
}
catch {
    exit 1
}
    )

    FileDelete, %psPath%
    FileAppend, %ps%, %psPath%, UTF-8
    RunWait, %ComSpec% /c powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File "%psPath%",, Hide UseErrorLevel
    exitCode := ErrorLevel
    FileDelete, %psPath%

    return (exitCode = 0 && FileExist(outputPath))
}


QI_ConvertPngLikeToWhiteBackground(sourcePath, outputPath)
{
    ; JPG/GIF/BMP는 Edge로 표준 PNG화하되 흰색 배경을 사용합니다.
    return QI_ConvertWebImageToPng(sourcePath, outputPath)
}


QI_ConvertWebImageToPng(sourcePath, outputPath)
{
    if (!FileExist(sourcePath))
        return false

    edge := QI_FindEdge()
    if (edge = "")
        return false

    htmlPath := A_Temp . "\SSOK_QI_Render_" . A_TickCount . ".html"

    uri := "file:///" . StrReplace(sourcePath, "\", "/")
    uri := StrReplace(uri, " ", "%20")
    uri := StrReplace(uri, "#", "%23")
    uri := StrReplace(uri, "&", "%26")
    uri := StrReplace(uri, "'", "%27")

    ; 흰색 배경을 명시하여 PNG의 투명 영역이 검게 변하지 않도록 합니다.
    html =
    (
<!doctype html>
<html>
<head>
<meta charset="utf-8">
<style>
html,body{margin:0;padding:0;background:#fff;overflow:hidden;}
img{display:block;max-width:1200px;max-height:900px;width:auto;height:auto;}
</style>
</head>
<body><img src="%uri%"></body>
</html>
    )

    FileDelete, %htmlPath%
    FileAppend, %html%, %htmlPath%, UTF-8

    htmlUri := "file:///" . StrReplace(htmlPath, "\", "/")
    htmlUri := StrReplace(htmlUri, " ", "%20")

    FileDelete, %outputPath%

    cmd := """" . edge . """ --headless=new --disable-gpu --hide-scrollbars --force-device-scale-factor=1 --window-size=1200,900 --virtual-time-budget=300 --default-background-color=FFFFFFFF --screenshot=""" . outputPath . """ """ . htmlUri . """"
    RunWait, %cmd%,, Hide UseErrorLevel

    FileDelete, %htmlPath%

    if (ErrorLevel != 0 || !FileExist(outputPath))
        return false

    croppedPath := A_Temp . "\SSOK_QI_CROP_" . A_TickCount . ".png"
    FileDelete, %croppedPath%

    if (QI_CropPngToContent(outputPath, croppedPath))
    {
        FileMove, %croppedPath%, %outputPath%, 1
        return true
    }

    FileDelete, %croppedPath%
    return true
}


QI_CropPngToContent(sourcePath, outputPath)
{
    ; AHK continuation-section 문법과 충돌하지 않도록 PowerShell을 한 줄씩
    ; 명확하게 구성합니다. 실제 이미지 영역만 잘라냅니다.
    psPath := A_Temp . "\SSOK_QI_Crop_" . A_TickCount . ".ps1"
    src := StrReplace(sourcePath, "'", "''")
    dst := StrReplace(outputPath, "'", "''")

    ps =
    (
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase
$src = '%src%'
$dst = '%dst%'
try {
    $fs = [System.IO.File]::OpenRead($src)
    $decoder = New-Object System.Windows.Media.Imaging.PngBitmapDecoder($fs, [System.Windows.Media.Imaging.BitmapCreateOptions]::PreservePixelFormat, [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad)
    $fs.Close()
    $bmp = $decoder.Frames[0]
    $w = $bmp.PixelWidth
    $h = $bmp.PixelHeight
    $stride = $w * 4
    $bytes = New-Object byte[] ($stride * $h)
    $fmt = New-Object System.Windows.Media.Imaging.FormatConvertedBitmap
    $fmt.BeginInit()
    $fmt.Source = $bmp
    $fmt.DestinationFormat = [System.Windows.Media.PixelFormats]::Bgra32
    $fmt.EndInit()
    $fmt.Freeze()
    $fmt.CopyPixels($bytes, $stride, 0)
    $minX = $w
    $minY = $h
    $maxX = -1
    $maxY = -1
    for ($y = 0; $y -lt $h; $y++) {
        $row = $y * $stride
        for ($x = 0; $x -lt $w; $x++) {
            $p = $row + ($x * 4)
            $b = $bytes[$p]
            $g = $bytes[$p + 1]
            $r = $bytes[$p + 2]
            $a = $bytes[$p + 3]
            if ($a -gt 0 -and ($r -lt 248 -or $g -lt 248 -or $b -lt 248)) {
                if ($x -lt $minX) { $minX = $x }
                if ($y -lt $minY) { $minY = $y }
                if ($x -gt $maxX) { $maxX = $x }
                if ($y -gt $maxY) { $maxY = $y }
            }
        }
    }
    if ($maxX -lt 0 -or $maxY -lt 0) { exit 2 }
    $minX = [Math]::Max(0, $minX - 1)
    $minY = [Math]::Max(0, $minY - 1)
    $maxX = [Math]::Min($w - 1, $maxX + 1)
    $maxY = [Math]::Min($h - 1, $maxY + 1)
    $cw = $maxX - $minX + 1
    $ch = $maxY - $minY + 1
    $rect = New-Object System.Windows.Int32Rect
    $rect.X = $minX
    $rect.Y = $minY
    $rect.Width = $cw
    $rect.Height = $ch
    $crop = New-Object System.Windows.Media.Imaging.CroppedBitmap -ArgumentList $bmp, $rect
    $crop.Freeze()
    $out = New-Object System.IO.FileStream($dst, [System.IO.FileMode]::Create)
    $enc = New-Object System.Windows.Media.Imaging.PngBitmapEncoder
    $enc.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($crop))
    $enc.Save($out)
    $out.Close()
    exit 0
}
catch {
    exit 1
}
    )

    FileDelete, %psPath%
    FileAppend, %ps%, %psPath%, UTF-8

    RunWait, %ComSpec% /c powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File "%psPath%",, Hide UseErrorLevel
    exitCode := ErrorLevel

    FileDelete, %psPath%
    return (exitCode = 0 && FileExist(outputPath))
}




QI_FindEdge()
{
    paths := []
    paths.Push(A_ProgramFiles . "\Microsoft\Edge\Application\msedge.exe")
    paths.Push(A_ProgramFiles . " (x86)\Microsoft\Edge\Application\msedge.exe")
    paths.Push(A_LocalAppData . "\Microsoft\Edge\Application\msedge.exe")

    for _, p in paths
    {
        if FileExist(p)
            return p
    }

    return ""
}


QI_IniDirectory()
{
    global QIIni
    SplitPath, QIIni, , QIBaseDir
    if (QIBaseDir = "")
        QIBaseDir := A_ScriptDir
    return QIBaseDir
}

; GDI+를 이용해 이미지 파일을 Windows 클립보드에 넣습니다.
; CF_DIB와 CF_BITMAP을 함께 제공하여 한글/HWP/엑셀/웹 등에서
; Ctrl+V로 이미지가 인식될 가능성을 높입니다.
; 외부 프로그램이나 PowerShell은 사용하지 않습니다.
QI_SetClipboardImage(imagePath)
{
    ; 이미지 클립보드 처리 실패가 SSOK 프로세스 종료로 이어지지 않도록
    ; Windows PowerShell STA + WPF 방식으로 클립보드에 이미지를 넣습니다.
    imagePath := Trim(imagePath)

    if (imagePath = "" || !FileExist(imagePath))
    {
        MsgBox, 48, SSOK 이미지 붙여넣기, 이미지 파일을 찾을 수 없습니다.`n%imagePath%
        return false
    }

    psPath := StrReplace(imagePath, "'", "''")

    ps =
    (
Add-Type -AssemblyName PresentationCore
$path = '%psPath%'
try {
    $img = New-Object System.Windows.Media.Imaging.BitmapImage
    $img.BeginInit()
    $img.CacheOption = [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad
    $img.UriSource = New-Object System.Uri($path)
    $img.EndInit()
    $img.Freeze()
    [System.Windows.Clipboard]::SetImage($img)
    exit 0
}
catch {
    exit 1
}
    )

    tmpPs := A_Temp . "\SSOK_ImageClipboard_" . A_TickCount . ".ps1"
    FileDelete, %tmpPs%
    FileAppend, %ps%, %tmpPs%, UTF-8

RunWait, %ComSpec% /c powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File "%tmpPs%",, Hide UseErrorLevel
    exitCode := ErrorLevel
    FileDelete, %tmpPs%

    if (exitCode != 0)
    {
        MsgBox, 48, SSOK 이미지 붙여넣기, 이미지를 클립보드에 넣지 못했습니다.`n`nSSOK는 종료되지 않습니다.
        return false
    }

    return true
}

QI_CreateDIBFromHBITMAP(hBitmap)
{
    ; GetObject로 BITMAP 구조체를 읽습니다.
    VarSetCapacity(bm, 32, 0)
    if (DllCall("GetObject", "Ptr", hBitmap, "Int", 32, "Ptr", &bm) = 0)
        return 0

    width := NumGet(bm, 4, "Int")
    height := NumGet(bm, 8, "Int")
    bpp := 32

    if (width <= 0 || height <= 0)
        return 0

    ; BITMAPINFOHEADER + 픽셀 데이터.
    rowBytes := ((width * bpp + 31) // 32) * 4
    imageSize := rowBytes * height
    totalSize := 40 + imageSize

    hMem := DllCall("GlobalAlloc", "UInt", 0x0042, "UPtr", totalSize, "Ptr")
    if (!hMem)
        return 0

    pMem := DllCall("GlobalLock", "Ptr", hMem, "Ptr")
    if (!pMem)
    {
        DllCall("GlobalFree", "Ptr", hMem)
        return 0
    }

    ; BITMAPINFOHEADER
    NumPut(40, pMem + 0, 0, "UInt")
    NumPut(width, pMem + 4, 0, "Int")
    NumPut(height, pMem + 8, 0, "Int")
    NumPut(1, pMem + 12, 0, "UShort")
    NumPut(32, pMem + 14, 0, "UShort")
    NumPut(0, pMem + 16, 0, "UInt") ; BI_RGB
    NumPut(imageSize, pMem + 20, 0, "UInt")
    NumPut(0, pMem + 24, 0, "Int")
    NumPut(0, pMem + 28, 0, "Int")
    NumPut(0, pMem + 32, 0, "UInt")
    NumPut(0, pMem + 36, 0, "UInt")

    ; HBITMAP -> DIB 픽셀
    hdc := DllCall("GetDC", "Ptr", 0, "Ptr")
    pixelsPtr := pMem + 40
    if !DllCall("GetDIBits", "Ptr", hdc, "Ptr", hBitmap, "UInt", 0, "UInt", height, "Ptr", 0, "Ptr", pMem, "UInt", 0)
    {
        ; 헤더를 이용한 실제 픽셀 읽기
        DllCall("GetDIBits", "Ptr", hdc, "Ptr", hBitmap, "UInt", 0, "UInt", height, "Ptr", pixelsPtr, "Ptr", pMem, "UInt", 0)
    }
    DllCall("ReleaseDC", "Ptr", 0, "Ptr", hdc)

    ; 위 호출 방식만으로는 일부 환경에서 픽셀이 채워지지 않을 수 있으므로
    ; 별도 화면 DC 방식으로 다시 시도합니다.
    hdc := DllCall("CreateCompatibleDC", "Ptr", 0, "Ptr")
    oldObj := DllCall("SelectObject", "Ptr", hdc, "Ptr", hBitmap, "Ptr")
    DllCall("GetDIBits", "Ptr", hdc, "Ptr", hBitmap, "UInt", 0, "UInt", height, "Ptr", pixelsPtr, "Ptr", pMem, "UInt", 0)
    DllCall("SelectObject", "Ptr", hdc, "Ptr", oldObj)
    DllCall("DeleteDC", "Ptr", hdc)

    DllCall("GlobalUnlock", "Ptr", hMem)
    return hMem
}


QI_GdipStartup(ByRef token)
{
    VarSetCapacity(si, 16, 0)
    NumPut(1, si, 0, "UInt")
    token := 0
    return DllCall("gdiplus\GdiplusStartup", "Ptr*", token, "Ptr", &si, "Ptr", 0) = 0
}

QI_GdipShutdown(token)
{
    if (token)
        DllCall("gdiplus\GdiplusShutdown", "Ptr", token)
}


; =========================================================
; 10번 날짜 기능
; - 오늘: 오늘 날짜(요일)
; - 이번 월금: 이번 주 월요일~금요일
; - 만나이: 선택한 생년월일 옆에 오늘 기준 만나이 표시
; - 요일: 선택한 날짜 옆에 요일 표시
; - 날짜 형식: 2026.9.21. -> 2026. 9. 21. -> 2026-09-21 순환
; =========================================================
QI_DateToday:
    Gosub, QI_MakeTodayDate
    ; 오늘 버튼은 현재 시간 없이 오늘 날짜 + 요일만 입력합니다.
    QIInputText := QIYear . ". " . QIMonth . ". " . QIDay . ".(" . QIYoil . ")"
    Gosub, QI_PasteText
return

QI_DateThisWeek:
    QIWeekMonday := A_Now
    QIWeekOffset := Mod(A_WDay + 5, 7)
    QIWeekOffset := -QIWeekOffset
    EnvAdd, QIWeekMonday, %QIWeekOffset%, Days

    QIWeekFriday := QIWeekMonday
    EnvAdd, QIWeekFriday, 4, Days

    FormatTime, QIWY1, %QIWeekMonday%, yyyy
    FormatTime, QIWM1, %QIWeekMonday%, M
    FormatTime, QIWD1, %QIWeekMonday%, d
    FormatTime, QIWW1, %QIWeekMonday%, WDay
    FormatTime, QIWM2, %QIWeekFriday%, M
    FormatTime, QIWD2, %QIWeekFriday%, d
    FormatTime, QIWW2, %QIWeekFriday%, WDay

    QIWeekDays := ["일", "월", "화", "수", "목", "금", "토"]
    QIInputText := QIWY1 . ". " . QIWM1 . ". " . QIWD1 . ".(" . QIWeekDays[QIWW1] . ")~" . QIWM2 . ". " . QIWD2 . ".(" . QIWeekDays[QIWW2] . ")"
    Gosub, QI_PasteText
return

QI_DateAge:
    if (!QI_DateGetSelection(QISelectedDateText, QISelectedOldClip))
    {
        ToolTip, 만나이는 생년월일을 먼저 블록 지정해야 합니다.
        SetTimer, QI_RemoveToolTip, -1600
        return
    }

    if (!QI_ParseSimpleDate(QISelectedDateText, QIBirthY, QIBirthM, QIBirthD, QIBirthStyle))
    {
        ToolTip, 선택한 날짜를 인식하지 못했습니다. 예: 2026. 1.1.
        SetTimer, QI_RemoveToolTip, -1700
        return
    }

    QITodayNumber := (A_YYYY + 0) * 10000 + (A_MM + 0) * 100 + (A_DD + 0)
    QIBirthNumber := QIBirthY * 10000 + QIBirthM * 100 + QIBirthD
    if (QIBirthNumber > QITodayNumber)
    {
        ToolTip, 생년월일이 오늘보다 늦습니다.
        SetTimer, QI_RemoveToolTip, -1500
        return
    }

    QIAge := (A_YYYY + 0) - QIBirthY
    if (((A_MM + 0) * 100 + (A_DD + 0)) < (QIBirthM * 100 + QIBirthD))
        QIAge -= 1

    QISelectedDateText := Trim(QISelectedDateText, " `t`r`n")
    QIBaseY := A_YYYY + 0
    QIBaseM := A_MM + 0
    QIBaseD := A_DD + 0
    QIInputText := QISelectedDateText . " (만" . QIAge . "세, " . QIBaseY . "." . QIBaseM . "." . QIBaseD . ".기준)"
    Gosub, QI_PasteText
return

QI_DateWeekday:
    if (!QI_DateGetSelection(QISelectedDateText, QISelectedOldClip))
    {
        ToolTip, 요일을 표시할 날짜를 먼저 블록 지정해야 합니다.
        SetTimer, QI_RemoveToolTip, -1600
        return
    }

    if (!QI_ParseSimpleDate(QISelectedDateText, QIDateY, QIDateM, QIDateD, QIDateStyle))
    {
        ToolTip, 선택한 날짜를 인식하지 못했습니다.
        SetTimer, QI_RemoveToolTip, -1500
        return
    }

    QIDateStamp := Format("{:04}{:02}{:02}000000", QIDateY, QIDateM, QIDateD)
    FormatTime, QIDateWDay, %QIDateStamp%, WDay
    QIDateDays := ["일", "월", "화", "수", "목", "금", "토"]
    QISelectedDateText := Trim(QISelectedDateText, " `t`r`n")
    QIInputText := QISelectedDateText . "(" . QIDateDays[QIDateWDay] . ")"
    Gosub, QI_PasteText
return

QI_DateFormatToggle:
    ; 날짜 형식은 선택 영역 전체를 그대로 가져와 여러 날짜를 한꺼번에 변환합니다.
    ; 첫 번째로 인식된 날짜의 현재 형식을 기준으로 다음 형식을 정하고,
    ; 선택 영역 안의 모든 날짜를 같은 형식으로 통일합니다.
    if (!QI_DateGetSelection(QISelectedDateText, QISelectedOldClip, false))
    {
        ToolTip, 형식을 바꿀 날짜를 먼저 블록 지정해야 합니다.
        SetTimer, QI_RemoveToolTip, -1600
        return
    }

    if (!QI_BatchFormatDates(QISelectedDateText, QIFormattedDateText, QIChangedDateCount))
    {
        ToolTip, 선택 영역에서 날짜 형식을 인식하지 못했습니다.
        SetTimer, QI_RemoveToolTip, -1500
        return
    }

    QIInputText := QIFormattedDateText
    Gosub, QI_PasteText
return

QI_DateGetSelection(ByRef outText, ByRef oldClip, trimSelection := true)
{
    global QILastTargetHwnd

    oldClip := ClipboardAll
    outText := ""

    if (QILastTargetHwnd != "")
    {
        WinActivate, ahk_id %QILastTargetHwnd%
        WinWaitActive, ahk_id %QILastTargetHwnd%,, 0.6
        Sleep, 80
    }

    if (!SSOK_Tool_CopyClipboardText(QIDateSelectionRaw, 0.35, 2))
    {
        Clipboard := oldClip
        return false
    }

    if (trimSelection)
        outText := Trim(QIDateSelectionRaw, " `t`r`n")
    else
        outText := QIDateSelectionRaw

    Clipboard := oldClip
    return (Trim(outText, " `t`r`n") != "")
}

; 선택 영역 안의 여러 날짜를 한 번에 같은 형식으로 변환
; 순환: 2026. 9. 21. -> 2026. 9. 21.(월) -> 2026.9.21. -> 2026-09-21 -> 2026. 9. 21.
; 추가 인식: 2026.9.21(마지막 점 없음), 2026/9/21, 2026년 9월 21일
; 요일이 이미 붙은 날짜도 하나의 날짜로 통째로 인식하여 일괄 변환
QI_BatchFormatDates(text, ByRef outText, ByRef changedCount)
{
    changedCount := 0
    outText := text

    ; 날짜가 문장 안에 여러 개 있어도 각각 찾습니다.
    ; 점(.) 날짜는 마지막 점이 없어도 인식하며, (월) / (월요일) 같은 요일도 함께 잡습니다.
    ; 앞뒤가 숫자로 바로 이어지는 경우는 날짜로 잘못 인식하지 않습니다.
    pattern := "O)(?<!\d)(\d{4}\s*\.\s*\d{1,2}\s*\.\s*\d{1,2}\s*\.?(?:\s*\([일월화수목금토](?:요일)?\))?|\d{4}-\d{1,2}-\d{1,2}|\d{4}/\d{1,2}/\d{1,2}|\d{4}\s*년\s*\d{1,2}\s*월\s*\d{1,2}\s*일)(?!\d)"

    matches := []
    firstStyle := ""
    searchPos := 1

    while (searchPos := RegExMatch(text, pattern, dm, searchPos))
    {
        rawDate := dm.Value(0)
        if (QI_ParseBatchDate(rawDate, dy, dmo, dd, dstyle))
        {
            if (firstStyle = "")
                firstStyle := dstyle

            matches.Push({pos: dm.Pos(0), len: dm.Len(0), y: dy, m: dmo, d: dd})
        }

        nextPos := dm.Pos(0) + dm.Len(0)
        if (nextPos <= searchPos)
            nextPos := searchPos + 1
        searchPos := nextPos
    }

    if (!matches.MaxIndex())
        return false

    ; 첫 날짜의 현재 형식을 기준으로 모든 날짜를 같은 다음 형식으로 통일합니다.
    ; 마지막 점이 없는 점(.) 형식은 입력용으로만 인정하고, 첫 클릭에서는 공백 점 형식으로 정규화합니다.
    if (firstStyle = "spaced")
        targetStyle := "weekday"
    else if (firstStyle = "weekday")
        targetStyle := "compact"
    else if (firstStyle = "compact")
        targetStyle := "dash"
    else if (firstStyle = "dash")
        targetStyle := "spaced"
    else
        targetStyle := "spaced"

    result := ""
    cursor := 1

    for _, item in matches
    {
        result .= SubStr(text, cursor, item.pos - cursor)
        result .= QI_FormatDateStyle(item.y, item.m, item.d, targetStyle)
        cursor := item.pos + item.len
        changedCount += 1
    }

    result .= SubStr(text, cursor)
    outText := result
    return true
}

QI_ParseBatchDate(dateText, ByRef y, ByRef m, ByRef d, ByRef style)
{
    dateText := Trim(dateText, " `t`r`n")
    style := ""

    ; 요일 포함 형식을 가장 먼저 검사해야 날짜 뒤의 (월)까지 한 덩어리로 처리됩니다.
    if (RegExMatch(dateText, "^(\d{4})\s*\.\s*(\d{1,2})\s*\.\s*(\d{1,2})\s*\.\s*\([일월화수목금토](?:요일)?\)$", md))
        style := "weekday"
    else if (RegExMatch(dateText, "^(\d{4})\.\s*(\d{1,2})\.\s*(\d{1,2})\.$", md))
    {
        ; 점 사이에 공백이 있으면 spaced, 없으면 compact로 구분합니다.
        if (RegExMatch(dateText, "\d\.\s+\d"))
            style := "spaced"
        else
            style := "compact"
    }
    else if (RegExMatch(dateText, "^(\d{4})\s*\.\s*(\d{1,2})\s*\.\s*(\d{1,2})$", md))
        style := "dot_nofinal"
    else if (RegExMatch(dateText, "^(\d{4})-(\d{1,2})-(\d{1,2})$", md))
        style := "dash"
    else if (RegExMatch(dateText, "^(\d{4})/(\d{1,2})/(\d{1,2})$", md))
        style := "slash"
    else if (RegExMatch(dateText, "^(\d{4})\s*년\s*(\d{1,2})\s*월\s*(\d{1,2})\s*일$", md))
        style := "korean"
    else
        return false

    y := md1 + 0
    m := md2 + 0
    d := md3 + 0

    if (m < 1 || m > 12 || d < 1 || d > 31)
        return false

    stamp := Format("{:04}{:02}{:02}000000", y, m, d)
    expected := Format("{:04}{:02}{:02}", y, m, d)
    FormatTime, checked, %stamp%, yyyyMMdd
    return (checked = expected)
}

QI_FormatDateStyle(y, m, d, style)
{
    if (style = "weekday")
    {
        stamp := Format("{:04}{:02}{:02}000000", y, m, d)
        FormatTime, wday, %stamp%, WDay
        days := ["일", "월", "화", "수", "목", "금", "토"]
        return y . ". " . m . ". " . d . ".(" . days[wday] . ")"
    }
    if (style = "compact")
        return y . "." . m . "." . d . "."
    if (style = "spaced")
        return y . ". " . m . ". " . d . "."
    return Format("{:04}-{:02}-{:02}", y, m, d)
}

QI_ParseSimpleDate(dateText, ByRef y, ByRef m, ByRef d, ByRef style)
{
    dateText := Trim(dateText, " `t`r`n")
    style := ""

    ; 단일 날짜 기능도 마지막 점이 없는 2026.9.21 및 요일 포함 날짜를 인식합니다.
    if (RegExMatch(dateText, "^(\d{4})\s*\.\s*(\d{1,2})\s*\.\s*(\d{1,2})\s*\.\s*\([일월화수목금토](?:요일)?\)$", md))
        style := "weekday"
    else if (RegExMatch(dateText, "^(\d{4})\s*\.\s*(\d{1,2})\s*\.\s*(\d{1,2})\s*\.?$", md))
        style := "dot"
    else if (RegExMatch(dateText, "^(\d{4})-(\d{1,2})-(\d{1,2})$", md))
        style := "dash"
    else
        return false

    y := md1 + 0
    m := md2 + 0
    d := md3 + 0

    if (m < 1 || m > 12 || d < 1 || d > 31)
        return false

    stamp := Format("{:04}{:02}{:02}000000", y, m, d)
    expected := Format("{:04}{:02}{:02}", y, m, d)
    FormatTime, checked, %stamp%, yyyyMMdd
    return (checked = expected)
}


; =========================================================
; 8번 저장 && 실행
; - 1~7번 현재 수정 내용은 저장
; - 원래 작업 창으로 돌아가 Shift+F2 날짜/요일/기간 기능 실행
; =========================================================
QI_Input8:
    ; 해제 상태에서만 현재 문구들을 저장합니다.
    ; 고정 상태에서는 저장하지 않고 날짜 기능만 실행합니다.
    if (!QIPinMode)
        Gosub, QI_SaveFromGui

    ; 해제 상태에서는 기존처럼 바로 닫고, 고정 상태에서는 창을 유지합니다.
    if (!QIPinMode)
        Gui, QIQuick:Destroy

    if (QILastTargetHwnd != "")
    {
        WinActivate, ahk_id %QILastTargetHwnd%
        Sleep, 150
    }

    Gosub, QI_RunDateTool
    QI_RestorePinnedGuiFocus()
return


; =========================================================
; 11번 특수문자 바로 클릭 입력
; =========================================================
QI_QuickSpecialPick:
    QISymbolIndex := RegExReplace(A_GuiControl, "\D")
    if (QISymbolIndex = "" || !IsObject(QISymbolMap))
        return

    QIInputText := QISymbolMap[QISymbolIndex]
    Gosub, QI_PasteText
return


; =========================================================
; 11번 특수문자 개별 선택 입력
; =========================================================
QI_Input9:
    Gosub, QI_ShowSpecialPicker
return

QI_ShowSpecialPicker:
    Gui, QISpecial:Destroy
    QISymbolMap := StrSplit("√|☞|⇒|▷|▶|●|◎|■|▣|「|」|【|】|〔|〕|《|》|『|』|◇|◆|★|△|▲|▽|▼|←|↑|↓|↔|☎|Ⅰ|Ⅱ|Ⅲ|Ⅳ|Ⅴ|①|②|③|④|⑤|℃|㎜|㎝|㎞|㎡|㎤|㎟|㎏|㈜|÷|×", "|")

    Gui, QISpecial:New, +AlwaysOnTop +ToolWindow, 특수문자 선택
    Gui, QISpecial:Font, s11 norm, Malgun Gothic

    Loop, % QISymbolMap.Length()
    {
        QISymbolIndex := A_Index
        QISymbol := QISymbolMap[QISymbolIndex]
        QISymbolCol := Mod(QISymbolIndex - 1, 3)
        QISymbolRow := Floor((QISymbolIndex - 1) / 3)
        QISymbolX := 10 + (QISymbolCol * 72)
        QISymbolY := 10 + (QISymbolRow * 30)
        QISymbolCtrl := "QISymbolBtn" . QISymbolIndex
        Gui, QISpecial:Add, Button, x%QISymbolX% y%QISymbolY% w62 h24 v%QISymbolCtrl% gQI_SpecialPick, %QISymbol%
    }

    Gui, QISpecial:Show, AutoSize, 특수문자 선택
return

QI_SpecialPick:
    QISymbolIndex := RegExReplace(A_GuiControl, "\D")
    if (QISymbolIndex = "" || !IsObject(QISymbolMap))
        return

    QIInputText := QISymbolMap[QISymbolIndex]
    Gui, QISpecial:Destroy
    Gosub, QI_PasteText
return

QISpecialGuiClose:
QISpecialGuiEscape:
    Gui, QISpecial:Destroy
    QI_RestorePinnedGuiFocus()
return


; =========================================================
; QI 8번 날짜/요일/기간 처리 전용
; - 블록 지정 없음: 오늘 날짜(요일) 현재 시간 입력
; - 단일 날짜 선택: 2026. 5. 5.(화) 형태로 보정
; - 날짜~날짜 선택: 양쪽 날짜 요일 보정 + , N일간 계산
; =========================================================
QI_RunDateTool:
    QIOldClip := ClipboardAll
    ; 블록 지정 여부 확인
    SSOK_Tool_CopyClipboardText(QISelectedDateRaw, 0.25, 2)
    QISelectedDate := Trim(QISelectedDateRaw)

    if (QISelectedDate != "")
    {
        QIDateText := QISelectedDate

        ; 따옴표 및 불필요 문자 제거
        QIDateText := StrReplace(QIDateText, "'", "")
        QIDateText := StrReplace(QIDateText, "’", "")
        QIDateText := StrReplace(QIDateText, "‘", "")
        QIDateText := StrReplace(QIDateText, "“", "")
        QIDateText := StrReplace(QIDateText, "”", "")
        QIDateText := StrReplace(QIDateText, "``", "")

        ; 기존 요일, 빈 괄호, 기간 표시 제거
        QIDateText := RegExReplace(QIDateText, "\([월화수목금토일]?\)", "")
        QIDateText := RegExReplace(QIDateText, "\(\s*총\s*[\d,]+\s*일\s*\)", "")
        QIDateText := RegExReplace(QIDateText, ",\s*[\d,]+\s*일간", "")
        QIDateText := RegExReplace(QIDateText, "\(\s*[\d,]+\s*일간\s*\)", "")
        QIDateText := RegExReplace(QIDateText, "\[\s*\d+\s*일간.*?\]", "")
        QIDateText := RegExReplace(QIDateText, "\s+", "")

        ; 날짜 범위: 26.5.1.~26.5.3. / 2026. 5. 1.~2026. 5. 3.
        if (RegExMatch(QIDateText, "^(\d{2}|\d{4})\.(\d{1,2})\.(\d{1,2})\.?[-~](\d{2}|\d{4})\.(\d{1,2})\.(\d{1,2})\.?$", m))
        {
            QIY1 := m1
            QIM1 := m2
            QID1 := m3
            QIY2 := m4
            QIM2 := m5
            QID2 := m6

            if (StrLen(QIY1) = 2)
                QIY1 := (QIY1 + 0 > 30) ? "19" . QIY1 : "20" . QIY1
            if (StrLen(QIY2) = 2)
                QIY2 := (QIY2 + 0 > 30) ? "19" . QIY2 : "20" . QIY2

            QIStartDate := QIY1 . Format("{:02}", QIM1) . Format("{:02}", QID1)
            QIEndDate := QIY2 . Format("{:02}", QIM2) . Format("{:02}", QID2)

            QITempDate := QIEndDate
            EnvSub, QITempDate, %QIStartDate%, Days
            QITotalDays := QITempDate + 1

            if (QITotalDays < 1)
            {
                Clipboard := QIOldClip
                ToolTip, 종료일이 시작일보다 빠릅니다.
                SetTimer, QI_RemoveToolTip, -1300
                return
            }

            FormatTime, QIWDay1, %QIStartDate%, WDay
            FormatTime, QIWDay2, %QIEndDate%, WDay
            QIDays := ["일", "월", "화", "수", "목", "금", "토"]
            QIYoil1 := QIDays[QIWDay1]
            QIYoil2 := QIDays[QIWDay2]

            QIResultDate := QIY1 . ". " . QIM1 . ". " . QID1 . ".(" . QIYoil1 . ")~" . QIY2 . ". " . QIM2 . ". " . QID2 . ".(" . QIYoil2 . "), " . QITotalDays . "일간"

            Clipboard := QIResultDate
            Send, ^v
            Sleep, 100
            Clipboard := QIOldClip
            return
        }

        ; 단일 날짜: 26.5.1. / 2026. 5. 1.
        if (RegExMatch(QIDateText, "^(\d{2}|\d{4})\.(\d{1,2})\.(\d{1,2})\.?$", m))
        {
            QIY := m1
            QIM := m2
            QID := m3

            if (StrLen(QIY) = 2)
                QIY := (QIY + 0 > 30) ? "19" . QIY : "20" . QIY

            QICalcDate := QIY . Format("{:02}", QIM) . Format("{:02}", QID)

            FormatTime, QIWDay, %QICalcDate%, WDay
            QIDays := ["일", "월", "화", "수", "목", "금", "토"]
            QIYoil := QIDays[QIWDay]

            QIResultDate := QIY . ". " . QIM . ". " . QID . ".(" . QIYoil . ")"

            Clipboard := QIResultDate
            Send, ^v
            Sleep, 100
            Clipboard := QIOldClip
            return
        }

        Clipboard := QIOldClip
        ToolTip, 날짜 형식을 찾지 못했습니다.
        SetTimer, QI_RemoveToolTip, -1300
        return
    }

    ; 블록 지정이 없으면 오늘 날짜(요일) 현재 시간 입력
    Gosub, QI_MakeTodayDate
    Clipboard := QITodayText
    Send, ^v
    Sleep, 100
    Clipboard := QIOldClip
return


; =========================================================
; 선택한 문구 자동 입력
; =========================================================
QI_PasteText:
    ; Win+F1 입력칸에서 Enter로 만든 줄바꿈을 그대로 입력하도록
    ; Windows 표준 CRLF로 정리합니다.
    QIInputText := StrReplace(QIInputText, "`r`n", "`n")
    QIInputText := StrReplace(QIInputText, "`r", "`n")
    QIInputText := StrReplace(QIInputText, "`n", "`r`n")

    if (QIInputText = "")
    {
        ToolTip, 입력할 문구가 비어 있습니다.
        SetTimer, QI_RemoveToolTip, -1200
        return
    }

    ; 해제 상태에서는 입력과 동시에 창을 닫고,
    ; 고정 상태에서는 창을 그대로 둔 채 원래 작업 창에 입력합니다.
    if (!QIPinMode)
        Gui, QIQuick:Destroy

    if (QILastTargetHwnd != "")
    {
        WinActivate, ahk_id %QILastTargetHwnd%
        WinWaitActive, ahk_id %QILastTargetHwnd%,, 0.6
        Sleep, 60
    }

    if (QI_CanTypeDirect(QIInputText))
    {
        QI_TypeDirect(QIInputText)
        Sleep, 120
        QI_RestorePinnedGuiFocus()
        return
    }

    QIOldClip := ClipboardAll
    if (!SSOK_Tool_SetClipboardTextWithWait(QIInputText, 0.7, 3))
    {
        Clipboard := QIOldClip
        ToolTip, 클립보드에 입력 문구를 담지 못했습니다.
        SetTimer, QI_RemoveToolTip, -1200
        QI_RestorePinnedGuiFocus()
        return
    }

    Send, ^v
    Sleep, 120

    Clipboard := QIOldClip
    QI_RestorePinnedGuiFocus()
return


QI_RestorePinnedGuiFocus()
{
    global QIPinMode, QIQuickHwnd

    if (!QIPinMode || QIQuickHwnd = "")
        return false

    if !WinExist("ahk_id " . QIQuickHwnd)
        return false

    WinActivate, ahk_id %QIQuickHwnd%
    WinWaitActive, ahk_id %QIQuickHwnd%,, 0.5
    GuiControl, QIQuick:Focus, QIFocusDummy
    return true
}

QI_CanTypeDirect(QIValue)
{
    if (StrLen(QIValue) > 200)
        return false
    return !RegExMatch(QIValue, "[^\x09\x0A\x0D\x20-\x7E]")
}

QI_TypeDirect(QIValue)
{
    QIValue := StrReplace(QIValue, "`r`n", "`n")
    QIValue := StrReplace(QIValue, "`r", "`n")

    Loop, Parse, QIValue
    {
        QIChar := A_LoopField
        if (QIChar = "`n")
            SendEvent, {Enter}
        else if (QIChar = "`t")
            SendEvent, {Tab}
        else
            SendRaw, %QIChar%
        Sleep, 15
    }
    return true
}


; =========================================================
; X 또는 Esc로 창 닫기
; 닫을 때도 현재 수정 내용 저장
; =========================================================
QIQuickGuiClose:
QIQuickGuiEscape:
    Gosub, QI_SaveFromGui
    Gui, QIQuick:Destroy
return


; =========================================================
; 툴팁 제거
; =========================================================
QI_RemoveToolTip:
    ToolTip
return


; =========================================================
; 여러 줄 저장용 인코딩 함수
; 줄바꿈을 ssok.ini 한 줄에 저장 가능하게 변환
; =========================================================
QI_EncodeText(QIValue)
{
    QIValue := StrReplace(QIValue, "%", "%25")
    QIValue := StrReplace(QIValue, "`r`n", "%0D%0A")
    QIValue := StrReplace(QIValue, "`n", "%0A")
    QIValue := StrReplace(QIValue, "`r", "%0D")
    return QIValue
}


; =========================================================
; 여러 줄 저장값 복원 함수
; =========================================================
QI_DecodeText(QIValue)
{
    QIValue := StrReplace(QIValue, "%0D%0A", "`r`n")
    QIValue := StrReplace(QIValue, "%0A", "`r`n")
    QIValue := StrReplace(QIValue, "%0D", "`r`n")
    QIValue := StrReplace(QIValue, "%25", "%")
    return QIValue
}


; --- 비밀번호 핫키는 보안상 제거됨 ---
; 개인 비밀번호/주소는 ssok.ini [PersonalHotstrings]에 별도 관리하세요.

SSOK_Tool_RemoveToolTip:
    ToolTip
return
SSOK_Tool_StandaloneOpenCalculator:
    if (!SSOK_ToolStandalone)
        return
    Gosub, SSOK_ShowCalculator
return

SSOK_Sidebar_Calc:
    Gosub, SSOK_ShowCalculator
return

SSOK_Tool_CopyClipboardText(ByRef outText, timeoutSeconds := 0.3, retries := 2, useInput := false)
{
    outText := ""
    Loop, %retries%
    {
        Clipboard := ""
        Sleep, 40
        if (useInput)
            SendInput, ^c
        else
            Send, ^c
        ClipWait, %timeoutSeconds%
        if (!ErrorLevel)
        {
            outText := Clipboard
            return true
        }
        Sleep, 80
    }
    return false
}

SSOK_Tool_SetClipboardTextWithWait(value, timeoutSeconds := 0.7, retries := 3)
{
    Loop, %retries%
    {
        Clipboard := ""
        Sleep, 30
        Clipboard := value
        ClipWait, %timeoutSeconds%
        if (!ErrorLevel)
            return true
        Sleep, 80
    }
    return false
}

SSOK_Tool_SaveUnifiedIni()
{
    if IsFunc("SSOK_SaveUnifiedIni")
        return Func("SSOK_SaveUnifiedIni").Call()
    return true
}

SSOK_Tool_GetSidebarAttachedGuiPos(guiW, guiH, ByRef outX, ByRef outY, forceLeft := false)
{
    global SSOK_SidebarHwnd, SSOK_SidebarMiniHwnd, SSOK_SidebarSavedY
    SysGet, SSOK_AttachWork, MonitorWorkArea
    gap := 8
    sideX := ""
    sideY := ""
    sideW := 112
    sideH := 650
    if (SSOK_SidebarHwnd != "")
        WinGetPos, sideX, sideY, sideW, sideH, ahk_id %SSOK_SidebarHwnd%
    if (sideX = "" && SSOK_SidebarMiniHwnd != "")
        WinGetPos, sideX, sideY, sideW, sideH, ahk_id %SSOK_SidebarMiniHwnd%
    if (sideX = "")
    {
        sideW := 112
        sideX := SSOK_AttachWorkRight - sideW
        if (SSOK_SidebarSavedY != "")
            sideY := SSOK_SidebarSavedY
        else
            sideY := SSOK_AttachWorkTop + 76
    }
    outX := sideX - guiW - (forceLeft ? 0 : gap)
    if (!forceLeft)
    {
        if (outX < SSOK_AttachWorkLeft)
            outX := sideX + sideW + gap
        if (outX + guiW > SSOK_AttachWorkRight)
            outX := SSOK_AttachWorkRight - guiW
        if (outX < SSOK_AttachWorkLeft)
            outX := SSOK_AttachWorkLeft
    }
    outY := sideY
    if (outY + guiH > SSOK_AttachWorkBottom)
        outY := SSOK_AttachWorkBottom - guiH
    if (outY < SSOK_AttachWorkTop)
        outY := SSOK_AttachWorkTop
}

SSOK_Tool_IsKoreaNonWorkday(date8)
{
    global SSOK_ToolStandalone
    if (!SSOK_ToolStandalone && IsFunc("SSOK_IsKoreaNonWorkday"))
        return Func("SSOK_IsKoreaNonWorkday").Call(date8)
    stamp := date8 . "000000"
    FormatTime, wday, %stamp%, WDay
    if (wday = 1 || wday = 7)
        return true
    md := SubStr(date8, 5, 4)
    return (md = "0101" || md = "0301" || md = "0505" || md = "0606"
        || md = "0815" || md = "1003" || md = "1009" || md = "1225")
}

SSOK_Tool_OpenUrlPreferred(url)
{
    if IsFunc("SSOK_OpenUrlPreferred")
        return Func("SSOK_OpenUrlPreferred").Call(url)
    Run, %url%,, UseErrorLevel
    return ErrorLevel ? "" : "default"
}

SSOK_Tool_QU_UrlEncode(value)
{
    _size := StrPut(value, "UTF-8")
    VarSetCapacity(_buf, _size, 0)
    _len := StrPut(value, &_buf, _size, "UTF-8") - 1
    _out := ""
    Loop, %_len%
    {
        _ch := NumGet(_buf, A_Index - 1, "UChar")
        if ((_ch >= 0x30 && _ch <= 0x39) || (_ch >= 0x41 && _ch <= 0x5A) || (_ch >= 0x61 && _ch <= 0x7A) || _ch = 0x2D || _ch = 0x2E || _ch = 0x5F || _ch = 0x7E)
            _out .= Chr(_ch)
        else if (_ch = 0x20)
            _out .= "+"
        else
            _out .= "%" . Format("{:02X}", _ch)
    }
    return _out
}

SSOK_Tool_ACC_ActivateBrowser(browserExe := "")
{
    if IsFunc("SSOK_ACC_ActivateBrowser")
        return Func("SSOK_ACC_ActivateBrowser").Call(browserExe)
    return
}

SSOK_Tool_CreateHwpxReportFromText(reportSource, templateName)
{
    if IsFunc("SSOK_CreateHwpxReportFromText")
        return Func("SSOK_CreateHwpxReportFromText").Call(reportSource, templateName)
    return false
}

SSOK_Tool_QU_NormalizeUrl(url)
{
    u := Trim(url)
    if (u = "")
        return ""
    if RegExMatch(u, "i)^(https?://|file:|mailto:)")
        return u
    return "https://" . u
}
SSOK_Tool_GetCalculatorPos(guiW, guiH, ByRef outX, ByRef outY)
{
    global SSOK_ToolStandalone
    global SSOK_SidebarHwnd, SSOK_SidebarMiniHwnd, SSOK_SidebarSavedY

    ; ssok_tool.ahk 단독 실행: 현재 주 모니터 작업영역 중앙
    if (SSOK_ToolStandalone)
    {
        SysGet, SSOK_ToolWork, MonitorWorkArea
        outX := SSOK_ToolWorkLeft + Floor((SSOK_ToolWorkRight - SSOK_ToolWorkLeft - guiW) / 2)
        outY := SSOK_ToolWorkTop + Floor((SSOK_ToolWorkBottom - SSOK_ToolWorkTop - guiH) / 2)

        if (outX < SSOK_ToolWorkLeft)
            outX := SSOK_ToolWorkLeft
        if (outY < SSOK_ToolWorkTop)
            outY := SSOK_ToolWorkTop
        return
    }

    ; ssok.ahk에서 Include된 경우:
    ; 기존 SSOK_Tool_GetSidebarAttachedGuiPos()와 동일한 위치 계산을 그대로 수행
    SysGet, SSOK_AttachWork, MonitorWorkArea
    gap := 8
    sideX := ""
    sideY := ""
    sideW := 112
    sideH := 650

    if (SSOK_SidebarHwnd != "")
        WinGetPos, sideX, sideY, sideW, sideH, ahk_id %SSOK_SidebarHwnd%
    if (sideX = "" && SSOK_SidebarMiniHwnd != "")
        WinGetPos, sideX, sideY, sideW, sideH, ahk_id %SSOK_SidebarMiniHwnd%
    if (sideX = "")
    {
        sideW := 112
        sideX := SSOK_AttachWorkRight - sideW
        if (SSOK_SidebarSavedY != "")
            sideY := SSOK_SidebarSavedY
        else
            sideY := SSOK_AttachWorkTop + 76
    }

    outX := sideX - guiW - gap
    if (outX < SSOK_AttachWorkLeft)
        outX := sideX + sideW + gap
    if (outX + guiW > SSOK_AttachWorkRight)
        outX := SSOK_AttachWorkRight - guiW
    if (outX < SSOK_AttachWorkLeft)
        outX := SSOK_AttachWorkLeft

    outY := sideY
    if (outY + guiH > SSOK_AttachWorkBottom)
        outY := SSOK_AttachWorkBottom - guiH
    if (outY < SSOK_AttachWorkTop)
        outY := SSOK_AttachWorkTop
}
SSOK_ShowCalculator:
    ; SSOK 본체에서 Include된 경우에는 기존 Windows 메뉴 차단 동작을 그대로 수행
    if (!SSOK_ToolStandalone)
    {
        SSOK_ToolMainLabel := "SSOK_WinHelp_BlockWindowsMenu"
        if IsLabel(SSOK_ToolMainLabel)
            Gosub, %SSOK_ToolMainLabel%
    }

    ; 단독 실행에서도 경력기간 탭이 정상 생성되도록 보장
    if !IsObject(SSOK_CareerSelected)
        SSOK_CareerSelected := []

    Gui, SSOKCalc:Destroy
    Gui, SSOKCalc:New, +AlwaysOnTop +ToolWindow +HwndSSOK_CalcHwnd, SSOK 행정업무 간편 계산기
    Gui, SSOKCalc:Margin, 12, 10
    Gui, SSOKCalc:Color, F7FBFF
    SSOK_CalcFormatting := false

    ; 1. 8개 모드 선택 탭 (1행 4개: 계산기, 날짜·요일, 나이.퇴직, 근무시간 / 2행 4개: 예산 산출내역, VAT 계산, 조달수수료, 입찰공고)
    Gui, SSOKCalc:Font, s8 bold, Malgun Gothic
    Gui, SSOKCalc:Add, Radio, x12 y10 w103 h26 vSSOK_CalcTab1 +0x1000 +Center Checked gSSOK_CalcModeExpression, ● 계산기
    Gui, SSOKCalc:Add, Radio, x121 y10 w103 h26 vSSOK_CalcTab2 +0x1000 +Center gSSOK_CalcModeDate, 날짜·요일
    Gui, SSOKCalc:Add, Radio, x230 y10 w103 h26 vSSOK_CalcTab3 +0x1000 +Center gSSOK_CalcModeAge, 나이.퇴직
    Gui, SSOKCalc:Add, Radio, x339 y10 w103 h26 vSSOK_CalcTab4 +0x1000 +Center gSSOK_CalcModeWorkday, 근무시간

    ; 2번째 탭 행: 예산 산출내역, VAT 계산, 조달수수료, 입찰공고
    Gui, SSOKCalc:Add, Radio, x12 y39 w103 h26 vSSOK_CalcTab6 +0x1000 +Center gSSOK_CalcModeBudget, 예산 산출내역
    Gui, SSOKCalc:Add, Radio, x121 y39 w103 h26 vSSOK_CalcTab7 +0x1000 +Center gSSOK_CalcModeVat, VAT 계산
    Gui, SSOKCalc:Add, Radio, x230 y39 w103 h26 vSSOK_CalcTab8 +0x1000 +Center gSSOK_CalcModeProcure, 조달수수료
    Gui, SSOKCalc:Add, Radio, x339 y39 w103 h26 vSSOK_CalcTab5 +0x1000 +Center gSSOK_CalcModeBid, 입찰공고

    ; 9. 예산 산출내역 바로 아래에 경력기간을 추가하고 오른쪽 3칸은 비워둠
    Gui, SSOKCalc:Add, Radio, x12 y68 w103 h20 vSSOK_CalcTab9 +0x1000 +Center gSSOK_CalcModeCareer, 경력기간

    ; 2. 도움말 안내
    Gui, SSOKCalc:Font, s8 norm c2A5C70, Malgun Gothic
    Gui, SSOKCalc:Add, Text, x12 y102 w536 h20 vSSOK_CalcHelp, 예: 1만원 * 3일  또는  (1.5만 원 + 2천 원) / 2명

    ; 3. 분리된 입력칸 1 & 2 (3배 대형화 h54)
    Gui, SSOKCalc:Font, s8 bold c333333, Malgun Gothic
    Gui, SSOKCalc:Add, Text, x12 y126 w262 h18 vSSOK_CalcPrompt1, 계산 수식 또는 금액 입력:
    Gui, SSOKCalc:Add, Text, x282 y126 w266 h18 vSSOK_CalcPrompt2, 추가 옵션:
    Gui, SSOKCalc:Font, s18 bold c173F52, Malgun Gothic
    Gui, SSOKCalc:Add, Edit, x12 y146 w536 h54 -WantReturn vSSOK_CalcInput1 gSSOK_CalcInput1Changed HwndSSOK_CalcInput1Hwnd
    Gui, SSOKCalc:Font, s15 bold c173F52, Malgun Gothic
    Gui, SSOKCalc:Add, Edit, x282 y146 w266 h54 -WantReturn vSSOK_CalcInput2 gSSOK_CalcDatePickChanged

    ; 날짜 선택 DateTime 컨트롤 (날짜·요일, 나이·퇴직, 입찰공고, 근무시간 전용)
    Gui, SSOKCalc:Font, s13 bold c173F52, Malgun Gothic
    Gui, SSOKCalc:Add, DateTime, x12 y146 w262 h42 vSSOK_CalcDate_Start Hidden gSSOK_CalcDatePickChanged, yyyy-MM-dd
    Gui, SSOKCalc:Add, DateTime, x12 y146 w262 h42 vSSOK_CalcAge_Birth Choose19900515 Hidden gSSOK_CalcDatePickChanged, yyyy-MM-dd
    Gui, SSOKCalc:Add, DateTime, x282 y146 w266 h42 vSSOK_CalcAge_Ref Hidden gSSOK_CalcDatePickChanged, yyyy-MM-dd
    Gui, SSOKCalc:Add, DateTime, x12 y146 w262 h42 vSSOK_CalcBid_Date Hidden gSSOK_CalcDatePickChanged, yyyy-MM-dd

    ; 근무시간 전용 DateTime 컨트롤 (일시 1분단위 정확 선택)
    FormatTime, todayWorkStart,, yyyyMMdd083000
    FormatTime, todayWorkEnd,, yyyyMMdd163000
    Gui, SSOKCalc:Font, s11 bold c173F52, Malgun Gothic
    Gui, SSOKCalc:Add, DateTime, x12 y146 w262 h42 vSSOK_CalcWork_Start Choose%todayWorkStart% Hidden gSSOK_CalcDatePickChanged, yyyy-MM-dd HH:mm
    Gui, SSOKCalc:Add, DateTime, x282 y146 w266 h42 vSSOK_CalcWork_End Choose%todayWorkEnd% Hidden gSSOK_CalcDatePickChanged, yyyy-MM-dd HH:mm

    ; 인정률 컨트롤 (날짜·요일 전용)
    Gui, SSOKCalc:Font, s8 bold c333333, Malgun Gothic
    Gui, SSOKCalc:Add, Text, x398 y210 w52 h20 Right vSSOK_CalcRateLabel, 인정률:
    Gui, SSOKCalc:Font, s9 bold c173F52, Malgun Gothic
    Gui, SSOKCalc:Add, Edit, x454 y207 w66 h24 Center -WantReturn vSSOK_CalcRate gSSOK_CalcDatePickChanged, 100
    Gui, SSOKCalc:Font, s8 bold c333333, Malgun Gothic
    Gui, SSOKCalc:Add, Text, x524 y210 w24 h20 Left vSSOK_CalcRateUnit, `%

    ; 조달수수료 계약 방식 선택 라디오 (조달수수료 전용)
    Gui, SSOKCalc:Font, s8 bold c173F52, Malgun Gothic
    Gui, SSOKCalc:Add, Radio, x12 y210 w150 h22 vSSOK_CalcProcureRad1 Group Checked gSSOK_CalcProcureTypeChanged, ● 내자구매 총액계약
    Gui, SSOKCalc:Add, Radio, x168 y210 w180 h22 vSSOK_CalcProcureRad2 gSSOK_CalcProcureTypeChanged, 종합쇼핑몰 일반 물품

    ; 4-1. 예산비목 선택 버튼 (예산 산출내역 전용)
    Gui, SSOKCalc:Font, s8 bold c173F52, Malgun Gothic
    Gui, SSOKCalc:Add, Text, x12 y210 w42 h22 vSSOK_CalcBudgetLabel, 비목:
    Gui, SSOKCalc:Font, s8 norm c222222, Malgun Gothic
    Gui, SSOKCalc:Add, Button, x56 y206 w74 h28 vSSOK_CalcBudgetBtn1 gSSOK_CalcBudgetBtnClick, 교육운영비
    Gui, SSOKCalc:Add, Button, x133 y206 w70 h28 vSSOK_CalcBudgetBtn2 gSSOK_CalcBudgetBtnClick, 운영수당
    Gui, SSOKCalc:Add, Button, x206 y206 w74 h28 vSSOK_CalcBudgetBtn3 gSSOK_CalcBudgetBtnClick, 일반수용비
    Gui, SSOKCalc:Add, Button, x283 y206 w74 h28 vSSOK_CalcBudgetBtn4 gSSOK_CalcBudgetBtnClick, 업무추진비
    Gui, SSOKCalc:Add, Button, x360 y206 w82 h28 vSSOK_CalcBudgetBtn5 gSSOK_CalcBudgetBtnClick, 비품비

    ; 4. 실행 버튼 영역 (계산 1.5배 길게: 295px / 결과 복사 60% 작게: 125px)
    Gui, SSOKCalc:Font, s9 bold, Malgun Gothic
    Gui, SSOKCalc:Add, Button, x12 y242 w455 h30 Default vSSOK_CalcCalculateBtn gSSOK_CalcCalculate, 계산 (Enter)
    Gui, SSOKCalc:Font, s9 norm, Malgun Gothic
    Gui, SSOKCalc:Add, Button, x400 y242 w148 h30 vSSOK_CalcCopyBtn gSSOK_CalcCopyResult, 결과 복사

    ; 5. 자릿수 옵션 (칸을 넓혀서 2줄 줄바꿈 방지)
    Gui, SSOKCalc:Font, s8 bold c173F52, Malgun Gothic
    Gui, SSOKCalc:Add, Text, x12 y280 w48 h20 vSSOK_CalcPrecisionLabel, 자릿수:
    Gui, SSOKCalc:Font, s8 norm c333333, Malgun Gothic
    Gui, SSOKCalc:Add, Radio, x65 y279 w55 h20 vSSOK_CalcRadPrec0 gSSOK_CalcPrecisionChanged Checked, 정수
    Gui, SSOKCalc:Add, Radio, x124 y279 w92 h20 vSSOK_CalcRadPrec1 gSSOK_CalcPrecisionChanged, 소수 1자리
    Gui, SSOKCalc:Add, Radio, x220 y279 w92 h20 vSSOK_CalcRadPrec2 gSSOK_CalcPrecisionChanged, 소수 2자리
    Gui, SSOKCalc:Add, Radio, x316 y279 w55 h20 vSSOK_CalcRadPrec4 gSSOK_CalcPrecisionChanged, 자동

    ; 6. 계산 결과 영역
    Gui, SSOKCalc:Font, s8 bold c173F52, Malgun Gothic
    Gui, SSOKCalc:Add, Text, x12 y308 w100 h18 vSSOK_CalcResultLabel, 계산 결과:
    Gui, SSOKCalc:Font, s10 bold c006C73, Malgun Gothic
    Gui, SSOKCalc:Add, Edit, x12 y330 w536 h170 ReadOnly +Multi +Wrap -WantReturn HwndSSOK_CalcResultHwnd vSSOK_CalcResult,

    ; =====================================================
    ; 경력기간 입력 영역 (최대 10개)
    ; 9개 메뉴 아래에 표시 / 선택 버튼으로 인정 여부 결정
    ; =====================================================
    thisYear := A_YYYY + 0
    ; 경력 기본값: 1번은 올해 3/1~다음 해 2월 말일, 2번부터 과거 연도 순으로 10개
    careerDefaultStarts := {}
    careerDefaultEnds := {}
    Loop, 10
    {
        idx := A_Index
        sy := thisYear - (idx - 1)
        ey := sy + 1
        careerDefaultStarts[idx] := sy . "0301000000"
        endDay := (Mod(ey, 4) = 0 && (Mod(ey, 100) != 0 || Mod(ey, 400) = 0)) ? 29 : 28
        careerDefaultEnds[idx] := ey . "02" . endDay . "000000"
    }

    Gui, SSOKCalc:Font, s11 bold c173F52, Malgun Gothic
    Gui, SSOKCalc:Add, Text, x12 y98 w536 h28 Hidden vSSOK_CareerTitle, 경력기간
    Gui, SSOKCalc:Font, s9 bold c173F52, Malgun Gothic
    Gui, SSOKCalc:Add, GroupBox, x12 y126 w536 h700 Hidden vSSOK_CareerGroup, 경력기간 입력
    Gui, SSOKCalc:Add, Text, x20 y148 w52 h20 Center Hidden vSSOK_CareerHeadV, 선택
    Gui, SSOKCalc:Add, Text, x74 y148 w28 h20 Center Hidden vSSOK_CareerHeadNo, 구분
    Gui, SSOKCalc:Add, Text, x104 y148 w112 h20 Center Hidden vSSOK_CareerHeadStart, 시작일
    Gui, SSOKCalc:Add, Text, x222 y148 w112 h20 Center Hidden vSSOK_CareerHeadEnd, 종료일
    Gui, SSOKCalc:Add, Text, x340 y148 w64 h20 Center Hidden vSSOK_CareerHeadRate, 인정률
    Gui, SSOKCalc:Add, Text, x412 y148 w98 h20 Center Hidden vSSOK_CareerHeadYMD, 인정 경력

    Gui, SSOKCalc:Font, s8 norm c173F52, Malgun Gothic
    SSOK_CareerYMDHwnd := {}
    Loop, 10
    {
        idx := A_Index
        y := 172 + ((idx - 1) * 40)
        ; 실제 CheckBox 컨트롤을 사용합니다.
        ; 1번은 경력기간 화면을 열 때 기본 선택(체크) 상태입니다.
        SSOK_CareerSelected[idx] := (idx = 1)
        checkOpt := (idx = 1) ? "Checked" : ""
        Gui, SSOKCalc:Add, CheckBox, x20 y%y% w52 h28 Center Hidden vSSOK_CareerUse%idx% gSSOK_CareerSelectionChanged %checkOpt%, 선택
        Gui, SSOKCalc:Add, Text, x74 y%y% w28 h28 Center +0x200 Hidden vSSOK_CareerNo%idx%, %idx%

        chooseStart := careerDefaultStarts[idx]
        chooseEnd := careerDefaultEnds[idx]

        Gui, SSOKCalc:Add, DateTime, x104 y%y% w112 h28 Hidden vSSOK_CareerStart%idx% Choose%chooseStart% gSSOK_CareerDateChanged, yyyy-MM-dd
        Gui, SSOKCalc:Add, DateTime, x222 y%y% w112 h28 Hidden vSSOK_CareerEnd%idx% Choose%chooseEnd% gSSOK_CareerDateChanged, yyyy-MM-dd
        ; 인정률: 0~100% 숫자 입력 + 실제 UpDown(▲▼) 조절
        Gui, SSOKCalc:Add, Edit, x340 y%y% w64 h28 Center Number Limit3 Hidden vSSOK_CareerRate%idx% gSSOK_CareerRateChanged, 100
        Gui, SSOKCalc:Add, UpDown, Hidden Range0-100 0x80 vSSOK_CareerRateUD%idx% gSSOK_CareerRateChanged, 100
        ; 개별 인정경력 출력칸은 1~10번을 실제 컨트롤명으로 명시합니다.
        ; 동적 v변수 바인딩 문제를 피하기 위한 방식입니다.
        if (idx = 1)
            Gui, SSOKCalc:Add, Text, x412 y%y% w98 h28 Center +0x200 Hidden HwndhCareerYMD vSSOK_CareerYMD1, -
        else if (idx = 2)
            Gui, SSOKCalc:Add, Text, x412 y%y% w98 h28 Center +0x200 Hidden HwndhCareerYMD vSSOK_CareerYMD2, -
        else if (idx = 3)
            Gui, SSOKCalc:Add, Text, x412 y%y% w98 h28 Center +0x200 Hidden HwndhCareerYMD vSSOK_CareerYMD3, -
        else if (idx = 4)

Gui, SSOKCalc:Add, Text, x412 y%y% w98 h28 Center +0x200 Hidden HwndhCareerYMD vSSOK_CareerYMD4, -
        else if (idx = 5)
            Gui, SSOKCalc:Add, Text, x412 y%y% w98 h28 Center +0x200 Hidden HwndhCareerYMD vSSOK_CareerYMD5, -
        else if (idx = 6)
            Gui, SSOKCalc:Add, Text, x412 y%y% w98 h28 Center +0x200 Hidden HwndhCareerYMD vSSOK_CareerYMD6, -
        else if (idx = 7)
            Gui, SSOKCalc:Add, Text, x412 y%y% w98 h28 Center +0x200 Hidden HwndhCareerYMD vSSOK_CareerYMD7, -
        else if (idx = 8)
            Gui, SSOKCalc:Add, Text, x412 y%y% w98 h28 Center +0x200 Hidden HwndhCareerYMD vSSOK_CareerYMD8, -
        else if (idx = 9)
            Gui, SSOKCalc:Add, Text, x412 y%y% w98 h28 Center +0x200 Hidden HwndhCareerYMD vSSOK_CareerYMD9, -
        else
            Gui, SSOKCalc:Add, Text, x412 y%y% w98 h28 Center +0x200 Hidden HwndhCareerYMD vSSOK_CareerYMD10, -

        SSOK_CareerYMDHwnd[idx] := hCareerYMD

        ; 컨트롤을 만들 때 V 변수도 즉시 초기화합니다.
        ; 첫 계산 전에 Submit에 의존하지 않아 기본 인정경력이 반드시 계산되도록 합니다.
    }

    Gui, SSOKCalc:Font, s9 bold c173F52, Malgun Gothic
    Gui, SSOKCalc:Add, Text, x22 y590 w95 h24 +0x200 Hidden vSSOK_CareerTotalLabel, 총 근무년한
    Gui, SSOKCalc:Add, Text, x120 y590 w180 h24 Center +0x200 Hidden vSSOK_CareerTotalYMD, 0년 0월 0일
    Gui, SSOKCalc:Add, Text, x280 y590 w258 h24 Center +0x200 Hidden vSSOK_CareerTotalMonths, 총 인정개월: 0개월
    Gui, SSOKCalc:Add, Text, x22 y620 w516 h24 Center +0x200 Hidden vSSOK_CareerTotalDays, 총 0일 (평일 0일 / 주말 0일) / 인정일수 0일

    ; 기간 중복 경고 표시
    Gui, SSOKCalc:Font, s9 bold cRed, Malgun Gothic
    Gui, SSOKCalc:Add, Text, x22 y646 w516 h20 Center +0x200 Hidden vSSOK_CareerWarnText,

    Gui, SSOKCalc:Font, s8 norm c2A5C70, Malgun Gothic
    Gui, SSOKCalc:Add, Text, x22 y670 w516 h38 Left Hidden vSSOK_CareerHelp1, ※ 선택 버튼을 누른 경력만 계산합니다. 시작일과 종료일이 같으면 1일로 계산합니다.`n※ 인정률은 경력별로 입력하며 기본값은 100입니다.
    Gui, SSOKCalc:Add, Text, x22 y712 w516 h42 Left Hidden vSSOK_CareerHelp2, 예시: 1번 = 올해 3월 1일 ~ 다음 해 2월 말일 / 2번 = 작년 3월 1일 ~ 올해 2월 말일.`n※ 윤년의 2월 말일은 29일이며, 선택된 기간이 서로 겹치면 중복 날짜는 한 번만 합산합니다.

    Gui, SSOKCalc:Add, Button, x22 y770 w516 h34 Hidden vSSOK_CareerCopyBtn gSSOK_CareerCopy, 경력 결과 복사
    SSOK_Tool_GetCalculatorPos(680, 850, SSOK_CalcWinX, SSOK_CalcWinY)
    if (SSOK_SidebarHwnd != "")
    {
        WinGetPos, _sbX, _sbY,,, ahk_id %SSOK_SidebarHwnd%
        if (_sbX != "")
            SSOK_CalcWinX := Max(0, _sbX - 562), SSOK_CalcWinY := _sbY
    }
    Gui, SSOKCalc:Show, x%SSOK_CalcWinX% y%SSOK_CalcWinY% w560 h850, SSOK 행정업무 간편 계산기

    SSOK_CalcMode := "expr"
    SSOK_CalcPrecision := 1
    SSOK_CalcBudgetCat := "교육운영비"
    Gosub, SSOK_CalcApplyModeUI
    GuiControl, SSOKCalc:Focus, SSOK_CalcInput1
return

SSOK_CalcApplyModeUI:
    Gosub, SSOK_CalcUpdateModeTabs

    ; 1. 결과창 완전 초기화
    GuiControl, SSOKCalc:, SSOK_CalcResult,
    GuiControl, SSOKCalc:Text, SSOK_CalcResult,
    if (SSOK_CalcResultHwnd)
        DllCall("user32\SetWindowText", "Ptr", SSOK_CalcResultHwnd, "Str", "")
    GuiControl, SSOKCalc:+Redraw, SSOK_CalcResult

    ; 경력기간에서 돌아와도 공통 제목과 결과 영역을 다시 표시합니다.
    GuiControl, SSOKCalc:Show, SSOK_CalcHelp
    GuiControl, SSOKCalc:Show, SSOK_CalcPrompt1
    GuiControl, SSOKCalc:Show, SSOK_CalcResultLabel
    GuiControl, SSOKCalc:Show, SSOK_CalcResult
    GuiControl, SSOKCalc:Hide, SSOK_CareerWarnText

    ; 특수 모드 전용 컨트롤 기본 숨김
    GuiControl, SSOKCalc:Hide, SSOK_CalcRateLabel
    GuiControl, SSOKCalc:Hide, SSOK_CalcRate
    GuiControl, SSOKCalc:Hide, SSOK_CalcRateUnit
    GuiControl, SSOKCalc:Hide, SSOK_CalcProcureRad1
    GuiControl, SSOKCalc:Hide, SSOK_CalcProcureRad2
    GuiControl, SSOKCalc:Hide, SSOK_CalcDate_Start
    GuiControl, SSOKCalc:Hide, SSOK_CalcAge_Birth
    GuiControl, SSOKCalc:Hide, SSOK_CalcAge_Ref
    GuiControl, SSOKCalc:Hide, SSOK_CalcBid_Date
    GuiControl, SSOKCalc:Hide, SSOK_CalcWork_Start
    GuiControl, SSOKCalc:Hide, SSOK_CalcWork_End

    ; 경력기간 전용 컨트롤은 기본적으로 숨김
    GuiControl, SSOKCalc:Hide, SSOK_CareerTitle
    GuiControl, SSOKCalc:Hide, SSOK_CareerGroup
    GuiControl, SSOKCalc:Hide, SSOK_CareerHeadNo
    GuiControl, SSOKCalc:Hide, SSOK_CareerHeadStart
    GuiControl, SSOKCalc:Hide, SSOK_CareerHeadEnd
    GuiControl, SSOKCalc:Hide, SSOK_CareerHeadV
    GuiControl, SSOKCalc:Hide, SSOK_CareerHeadRate
    GuiControl, SSOKCalc:Hide, SSOK_CareerHeadYMD
    Loop, 10
    {
        idx := A_Index
        GuiControl, SSOKCalc:Hide, % "SSOK_CareerUse" . idx
        GuiControl, SSOKCalc:Hide, % "SSOK_CareerNo" . idx
        GuiControl, SSOKCalc:Hide, % "SSOK_CareerStart" . idx
        GuiControl, SSOKCalc:Hide, % "SSOK_CareerEnd" . idx
        GuiControl, SSOKCalc:Hide, % "SSOK_CareerRate" . idx
        GuiControl, SSOKCalc:Hide, % "SSOK_CareerRateUD" . idx
        GuiControl, SSOKCalc:Hide, % "SSOK_CareerYMD" . idx
    }
    GuiControl, SSOKCalc:Hide, SSOK_CareerTotalLabel
    GuiControl, SSOKCalc:Hide, SSOK_CareerTotalYMD
    GuiControl, SSOKCalc:Hide, SSOK_CareerTotalMonths
    GuiControl, SSOKCalc:Hide, SSOK_CareerTotalDays
    GuiControl, SSOKCalc:Hide, SSOK_CareerHelp1
    GuiControl, SSOKCalc:Hide, SSOK_CareerHelp2
    GuiControl, SSOKCalc:Hide, SSOK_CareerCopyBtn

    ; 날짜/일시 선택 모드(date, age, bid, workday)는 Input1 숨김, 그 외 모드(expr, budget, vat, procure)는 무조건 표시 및 갱신
    if (SSOK_CalcMode = "date" || SSOK_CalcMode = "age" || SSOK_CalcMode = "bid" || SSOK_CalcMode = "workday")
        GuiControl, SSOKCalc:Hide, SSOK_CalcInput1
    else
    {
        GuiControl, SSOKCalc:Show, SSOK_CalcInput1
        GuiControl, SSOKCalc:+Redraw, SSOK_CalcInput1
    }

    FormatTime, todayDateStr,, yyyy-MM-dd
    FormatTime, todayTimeStr,, yyyy-MM-dd 08:30

    if (SSOK_CalcMode = "career")
    {
        if (SSOK_SidebarHwnd != "")
    {
        WinGetPos, _sbX, _sbY,,, ahk_id %SSOK_SidebarHwnd%
        if (_sbX != "")
            SSOK_CalcWinX := Max(0, _sbX - 562), SSOK_CalcWinY := _sbY
    }
    Gui, SSOKCalc:Show, x%SSOK_CalcWinX% y%SSOK_CalcWinY% w560 h850, SSOK 행정업무 간편 계산기 - 경력기간

        GuiControl, SSOKCalc:Hide, SSOK_CalcHelp
        GuiControl, SSOKCalc:Hide, SSOK_CalcPrompt1
        GuiControl, SSOKCalc:Hide, SSOK_CalcPrompt2
        GuiControl, SSOKCalc:Hide, SSOK_CalcInput1
        GuiControl, SSOKCalc:Hide, SSOK_CalcInput2
        GuiControl, SSOKCalc:Hide, SSOK_CalcDate_Start
        GuiControl, SSOKCalc:Hide, SSOK_CalcAge_Birth
        GuiControl, SSOKCalc:Hide, SSOK_CalcAge_Ref
        GuiControl, SSOKCalc:Hide, SSOK_CalcBid_Date
        GuiControl, SSOKCalc:Hide, SSOK_CalcWork_Start
        GuiControl, SSOKCalc:Hide, SSOK_CalcWork_End
        GuiControl, SSOKCalc:Hide, SSOK_CalcRateLabel
        GuiControl, SSOKCalc:Hide, SSOK_CalcRate
        GuiControl, SSOKCalc:Hide, SSOK_CalcRateUnit
        GuiControl, SSOKCalc:Hide, SSOK_CalcProcureRad1
        GuiControl, SSOKCalc:Hide, SSOK_CalcProcureRad2
        GuiControl, SSOKCalc:Hide, SSOK_CalcBudgetLabel
        GuiControl, SSOKCalc:Hide, SSOK_CalcBudgetBtn1
        GuiControl, SSOKCalc:Hide, SSOK_CalcBudgetBtn2
        GuiControl, SSOKCalc:Hide, SSOK_CalcBudgetBtn3
        GuiControl, SSOKCalc:Hide, SSOK_CalcBudgetBtn4
        GuiControl, SSOKCalc:Hide, SSOK_CalcBudgetBtn5
        GuiControl, SSOKCalc:Hide, SSOK_CalcCalculateBtn
        GuiControl, SSOKCalc:Hide, SSOK_CalcCopyBtn
        GuiControl, SSOKCalc:Hide, SSOK_CalcPrecisionLabel
        GuiControl, SSOKCalc:Hide, SSOK_CalcRadPrec0
        GuiControl, SSOKCalc:Hide, SSOK_CalcRadPrec1
        GuiControl, SSOKCalc:Hide, SSOK_CalcRadPrec2
        GuiControl, SSOKCalc:Hide, SSOK_CalcRadPrec4
        GuiControl, SSOKCalc:Hide, SSOK_CalcResultLabel
        GuiControl, SSOKCalc:Hide, SSOK_CalcResult

        GuiControl, SSOKCalc:Show, SSOK_CareerTitle
        GuiControl, SSOKCalc:Show, SSOK_CareerGroup
        GuiControl, SSOKCalc:Show, SSOK_CareerHeadNo
        GuiControl, SSOKCalc:Show, SSOK_CareerHeadStart
        GuiControl, SSOKCalc:Show, SSOK_CareerHeadEnd
        GuiControl, SSOKCalc:Show, SSOK_CareerHeadV
        GuiControl, SSOKCalc:Show, SSOK_CareerHeadRate
        GuiControl, SSOKCalc:Show, SSOK_CareerHeadYMD
        Loop, 10
        {
            idx := A_Index
            GuiControl, SSOKCalc:Show, % "SSOK_CareerUse" . idx
            GuiControl, SSOKCalc:Show, % "SSOK_CareerNo" . idx
            GuiControl, SSOKCalc:Show, % "SSOK_CareerStart" . idx
            GuiControl, SSOKCalc:Show, % "SSOK_CareerEnd" . idx
            GuiControl, SSOKCalc:Show, % "SSOK_CareerRate" . idx
            GuiControl, SSOKCalc:Show, % "SSOK_CareerRateUD" . idx
            GuiControl, SSOKCalc:Show, % "SSOK_CareerYMD" . idx
            SSOK_CareerShowYMD(idx)
        }
        GuiControl, SSOKCalc:Show, SSOK_CareerTotalLabel
        GuiControl, SSOKCalc:Show, SSOK_CareerTotalYMD
        GuiControl, SSOKCalc:Show, SSOK_CareerTotalMonths
        GuiControl, SSOKCalc:Show, SSOK_CareerTotalDays
        GuiControl, SSOKCalc:Show, SSOK_CareerUse1
        GuiControl, SSOKCalc:Show, SSOK_CareerWarnText
        GuiControl, SSOKCalc:+Redraw, SSOK_CareerTotalYMD
        GuiControl, SSOKCalc:+Redraw, SSOK_CareerTotalMonths
        GuiControl, SSOKCalc:+Redraw, SSOK_CareerTotalDays
        GuiControl, SSOKCalc:Show, SSOK_CareerHelp1
        GuiControl, SSOKCalc:Show, SSOK_CareerHelp2
        GuiControl, SSOKCalc:Show, SSOK_CareerCopyBtn

        Gosub, SSOK_CareerCalculate
        SetTimer, SSOK_CareerInitialCalculate, -100
        return
    }
    else if (SSOK_CalcMode = "budget")
    {
        SSOK_CalcSetPrecisionVisible(false)
        ; 계산(Enter) 버튼은 예산 모드에서 완전 격리/숨김 (중복 오버랩 방지)
        GuiControl, SSOKCalc:Move, SSOK_CalcCalculateBtn, x-999 y-999 w10 h10
        GuiControl, SSOKCalc:Hide, SSOK_CalcCalculateBtn

        ; 예산 총액 입력칸: 높이 3배(h54), 글자 크기 2배(s18 bold)
        Gui, SSOKCalc:Font, s18 bold c173F52, Malgun Gothic
        GuiControl, SSOKCalc:Font, SSOK_CalcInput1
        GuiControl, SSOKCalc:Move, SSOK_CalcInput1, x12 y146 w536 h54
        GuiControl, SSOKCalc:Show, SSOK_CalcInput1

        ; 예산비목은 입력칸 하단(y200) 아래 독립된 행에 배치
        GuiControl, SSOKCalc:Move, SSOK_CalcBudgetLabel, x12 y210 w42 h22
        GuiControl, SSOKCalc:Move, SSOK_CalcBudgetBtn1, x56 y206 w74 h28
        GuiControl, SSOKCalc:Move, SSOK_CalcBudgetBtn2, x133 y206 w70 h28
        GuiControl, SSOKCalc:Move, SSOK_CalcBudgetBtn3, x206 y206 w74 h28
        GuiControl, SSOKCalc:Move, SSOK_CalcBudgetBtn4, x283 y206 w74 h28
        GuiControl, SSOKCalc:Move, SSOK_CalcBudgetBtn5, x360 y206 w82 h28

        GuiControl, SSOKCalc:Show, SSOK_CalcBudgetLabel
        GuiControl, SSOKCalc:Show, SSOK_CalcBudgetBtn1
        GuiControl, SSOKCalc:Show, SSOK_CalcBudgetBtn2
        GuiControl, SSOKCalc:Show, SSOK_CalcBudgetBtn3
        GuiControl, SSOKCalc:Show, SSOK_CalcBudgetBtn4
        GuiControl, SSOKCalc:Show, SSOK_CalcBudgetBtn5

        ; 결과 복사 버튼 전체 너비 배치
        GuiControl, SSOKCalc:Move, SSOK_CalcCopyBtn, x12 y242 w536 h30
        GuiControl, SSOKCalc:Show, SSOK_CalcCopyBtn
        GuiControl, SSOKCalc:Move, SSOK_CalcResultLabel, y308
        GuiControl, SSOKCalc:Move, SSOK_CalcResult, y330 h170

        GuiControl, SSOKCalc:, SSOK_CalcHelp, 예산 산출내역: 예산 총액을 입력하고 비목 버튼을 누르면 산출식이 자동 작성됩니다.
        GuiControl, SSOKCalc:, SSOK_CalcPrompt1, 예산 총액 입력 (예: 1,000,000):
        GuiControl, SSOKCalc:Move, SSOK_CalcPrompt1, x12 y126 w536
        GuiControl, SSOKCalc:Hide, SSOK_CalcPrompt2
        GuiControl, SSOKCalc:Hide, SSOK_CalcInput2

        GuiControlGet, vIn1, SSOKCalc:, SSOK_CalcInput1
        numStr := RegExReplace(vIn1, "[^0-9]", "")
        amt := Round(numStr + 0)
        if (amt <= 0)
            amt := 1000000
        else if (amt < 1000)
            amt := amt * 1000
        else
            amt := Round(amt / 1000) * 1000
        vIn1 := SSOK_CalcAddCommas(amt)
        GuiControl, SSOKCalc:, SSOK_CalcInput1, %vIn1%
        cat := (SSOK_CalcBudgetCat != "") ? SSOK_CalcBudgetCat : "교육운영비"
        res := SSOK_CalcGetBudgetBreakdown(cat, vIn1, autoFormula)
        SSOK_CalcSetResult(res)
    }
    else
    {
        ; 예산비목 버튼 숨김
        GuiControl, SSOKCalc:Hide, SSOK_CalcBudgetLabel
        GuiControl, SSOKCalc:Hide, SSOK_CalcBudgetBtn1
        GuiControl, SSOKCalc:Hide, SSOK_CalcBudgetBtn2
        GuiControl, SSOKCalc:Hide, SSOK_CalcBudgetBtn3
        GuiControl, SSOKCalc:Hide, SSOK_CalcBudgetBtn4
        GuiControl, SSOKCalc:Hide, SSOK_CalcBudgetBtn5

        ; 계산(1.5배 길게: w295) / 복사(60% 작게: w125) 버튼 배치 (y172)
        GuiControl, SSOKCalc:Move, SSOK_CalcCalculateBtn, x12 y242 w380 h30
        GuiControl, SSOKCalc:Move, SSOK_CalcCopyBtn, x400 y242 w148 h30
        GuiControl, SSOKCalc:Show, SSOK_CalcCalculateBtn
        GuiControl, SSOKCalc:Show, SSOK_CalcCopyBtn
        GuiControl, SSOKCalc:Text, SSOK_CalcCalculateBtn, 계산 (Enter)

        if (SSOK_CalcMode = "expr")
        {
            ; 일반계산: 대형 입력칸 (h54, s18 bold)
            Gui, SSOKCalc:Font, s18 bold c173F52, Malgun Gothic
            GuiControl, SSOKCalc:Font, SSOK_CalcInput1
            GuiControl, SSOKCalc:Move, SSOK_CalcInput1, x12 y146 w536 h54
            GuiControl, SSOKCalc:Show, SSOK_CalcInput1

            SSOK_CalcSetPrecisionVisible(true)
            GuiControl, SSOKCalc:Move, SSOK_CalcPrecisionLabel, y280
            GuiControl, SSOKCalc:Move, SSOK_CalcRadPrec0, y279
            GuiControl, SSOKCalc:Move, SSOK_CalcRadPrec1, y279
            GuiControl, SSOKCalc:Move, SSOK_CalcRadPrec2, y279
            GuiControl, SSOKCalc:Move, SSOK_CalcRadPrec4, y279

            GuiControl, SSOKCalc:Move, SSOK_CalcResultLabel, y308
            GuiControl, SSOKCalc:Move, SSOK_CalcResult, y330 h170
            GuiControl, SSOKCalc:, SSOK_CalcHelp, 예: 1만원 * 3일  또는  (1.5만 원 + 2천 원) / 2명
            GuiControl, SSOKCalc:, SSOK_CalcPrompt1, 계산 수식 또는 금액 입력:
            GuiControl, SSOKCalc:Move, SSOK_CalcPrompt1, x12 y126 w536
            GuiControl, SSOKCalc:Hide, SSOK_CalcPrompt2
            GuiControl, SSOKCalc:Hide, SSOK_CalcInput2
            GuiControlGet, vIn1, SSOKCalc:, SSOK_CalcInput1
            if (RegExMatch(vIn1, "^\s*\d{4}[./-]\d{1,2}"))
                GuiControl, SSOKCalc:, SSOK_CalcInput1,
        }
        else if (SSOK_CalcMode = "vat")
        {
            ; VAT 계산: 대형 입력칸 (h54, s18 bold)
            Gui, SSOKCalc:Font, s18 bold c173F52, Malgun Gothic
            GuiControl, SSOKCalc:Font, SSOK_CalcInput1
            GuiControl, SSOKCalc:Move, SSOK_CalcInput1, x12 y146 w536 h54
            GuiControl, SSOKCalc:Show, SSOK_CalcInput1

            SSOK_CalcSetPrecisionVisible(false)
            GuiControl, SSOKCalc:Text, SSOK_CalcCalculateBtn, VAT 계산 (Enter)
            GuiControl, SSOKCalc:Move, SSOK_CalcResultLabel, y280
            GuiControl, SSOKCalc:Move, SSOK_CalcResult, y304 h196
            GuiControl, SSOKCalc:, SSOK_CalcHelp, % "VAT 계산: 금액을 입력하면 공급가액(원가)과 부가세(10%)를 즉시 자동 계산합니다."
            GuiControl, SSOKCalc:, SSOK_CalcPrompt1, 금액 입력 (예: 10,000):
            GuiControl, SSOKCalc:Move, SSOK_CalcPrompt1, x12 y126 w536
            GuiControl, SSOKCalc:Hide, SSOK_CalcPrompt2
            GuiControl, SSOKCalc:Hide, SSOK_CalcInput2
            GuiControlGet, vIn1, SSOKCalc:, SSOK_CalcInput1
            if (Trim(vIn1) = "" || !RegExMatch(vIn1, "\d+"))
                GuiControl, SSOKCalc:, SSOK_CalcInput1, 10,000
        }
        else if (SSOK_CalcMode = "procure")
        {
            Gui, SSOKCalc:Font, s18 bold c173F52, Malgun Gothic
            GuiControl, SSOKCalc:Font, SSOK_CalcInput1
            GuiControl, SSOKCalc:Move, SSOK_CalcInput1, x12 y146 w536 h54
            GuiControl, SSOKCalc:Show, SSOK_CalcInput1

            SSOK_CalcSetPrecisionVisible(false)
            GuiControl, SSOKCalc:Text, SSOK_CalcCalculateBtn, 조달수수료 계산 (Enter)
            GuiControl, SSOKCalc:Move, SSOK_CalcCalculateBtn, x12 y242 w380 h30
            GuiControl, SSOKCalc:Move, SSOK_CalcCopyBtn, x400 y242 w148 h30
            GuiControl, SSOKCalc:Show, SSOK_CalcProcureRad1
            GuiControl, SSOKCalc:Show, SSOK_CalcProcureRad2
            GuiControl, SSOKCalc:Move, SSOK_CalcResultLabel, y308
            GuiControl, SSOKCalc:Move, SSOK_CalcResult, y330 h170
            GuiControl, SSOKCalc:, SSOK_CalcHelp, % "조달수수료: 계약(구매) 금액을 넣고 계약 방식을 선택하면 조달청 수수료를 즉시 계산합니다."
            GuiControl, SSOKCalc:, SSOK_CalcPrompt1, 계약(구매) 금액 입력 (예: 30,000,000 또는 3000만):
            GuiControl, SSOKCalc:Move, SSOK_CalcPrompt1, x12 y126 w536
            GuiControl, SSOKCalc:Hide, SSOK_CalcPrompt2
            GuiControl, SSOKCalc:Hide, SSOK_CalcInput2
            GuiControlGet, vIn1, SSOKCalc:, SSOK_CalcInput1
            if (Trim(vIn1) = "" || !RegExMatch(vIn1, "\d+"))
                GuiControl, SSOKCalc:, SSOK_CalcInput1, 30,000,000
        }
        else
        {
            ; 날짜·요일, 만나이, 근무시간, 입찰공고: 2개 대형 입력칸 (h54, s15 bold)
            Gui, SSOKCalc:Font, s15 bold c173F52, Malgun Gothic
            GuiControl, SSOKCalc:Font, SSOK_CalcInput1
            GuiControl, SSOKCalc:Font, SSOK_CalcInput2
            GuiControl, SSOKCalc:Move, SSOK_CalcInput1, x12 y146 w262 h42
            GuiControl, SSOKCalc:Move, SSOK_CalcInput2, x286 y146 w262 h42

            SSOK_CalcSetPrecisionVisible(false)
            GuiControl, SSOKCalc:Move, SSOK_CalcResultLabel, y280
            GuiControl, SSOKCalc:Move, SSOK_CalcResult, y304 h196
            GuiControl, SSOKCalc:Move, SSOK_CalcPrompt1, x12 y126 w262
            GuiControl, SSOKCalc:Move, SSOK_CalcPrompt2, x286 y126 w262
            GuiControl, SSOKCalc:Show, SSOK_CalcPrompt2
            GuiControl, SSOKCalc:Show, SSOK_CalcInput2

            if (SSOK_CalcMode = "date")
            {
                GuiControl, SSOKCalc:Hide, SSOK_CalcInput1
                GuiControl, SSOKCalc:Show, SSOK_CalcDate_Start
                GuiControl, SSOKCalc:Move, SSOK_CalcDate_Start, x12 y146 w262 h42
                GuiControl, SSOKCalc:Show, SSOK_CalcInput2
                Gui, SSOKCalc:Font, s13 bold c173F52, Malgun Gothic
                GuiControl, SSOKCalc:Font, SSOK_CalcInput2
                GuiControl, SSOKCalc:Move, SSOK_CalcInput2, x286 y146 w262 h42

                GuiControl, SSOKCalc:, SSOK_CalcHelp, 날짜·요일 계산: 날짜와 요일을 확인하거나 기간(+100일 등)을 계산합니다.
                GuiControl, SSOKCalc:, SSOK_CalcPrompt1, 시작일자:
                GuiControl, SSOKCalc:, SSOK_CalcPrompt2, 종료일자 또는 일수 (예: +100):

                ; 인정률 컨트롤 표시 및 버튼/결과창 이동
                GuiControl, SSOKCalc:Show, SSOK_CalcRateLabel
                GuiControl, SSOKCalc:Show, SSOK_CalcRate
                GuiControl, SSOKCalc:Show, SSOK_CalcRateUnit
                GuiControl, SSOKCalc:Move, SSOK_CalcCalculateBtn, x12 y242 w380 h30
                GuiControl, SSOKCalc:Move, SSOK_CalcCopyBtn, x400 y242 w148 h30
                GuiControl, SSOKCalc:Move, SSOK_CalcResultLabel, y280
                GuiControl, SSOKCalc:Move, SSOK_CalcResult, y304 h196
            }
            else if (SSOK_CalcMode = "age")
            {
                GuiControl, SSOKCalc:Hide, SSOK_CalcInput1
                GuiControl, SSOKCalc:Hide, SSOK_CalcInput2
                GuiControl, SSOKCalc:Show, SSOK_CalcAge_Birth
                GuiControl, SSOKCalc:Move, SSOK_CalcAge_Birth, x12 y146 w262 h42
                GuiControl, SSOKCalc:Show, SSOK_CalcAge_Ref
                GuiControl, SSOKCalc:Move, SSOK_CalcAge_Ref, x286 y146 w262 h42

                GuiControl, SSOKCalc:, SSOK_CalcHelp, 나이.퇴직: 생년월일을 넣으면 만 나이 및 공무원/공무직 정년퇴직일이 계산됩니다.
                GuiControl, SSOKCalc:, SSOK_CalcPrompt1, 생년월일:
                GuiControl, SSOKCalc:, SSOK_CalcPrompt2, 기준일:
            }
            else if (SSOK_CalcMode = "workday")
            {
                GuiControl, SSOKCalc:Hide, SSOK_CalcInput1
                GuiControl, SSOKCalc:Hide, SSOK_CalcInput2
                GuiControl, SSOKCalc:Show, SSOK_CalcWork_Start
                GuiControl, SSOKCalc:Move, SSOK_CalcWork_Start, x12 y146 w262 h42
                GuiControl, SSOKCalc:Show, SSOK_CalcWork_End
                GuiControl, SSOKCalc:Move, SSOK_CalcWork_End, x286 y146 w262 h42

                GuiControl, SSOKCalc:, SSOK_CalcHelp, 근무시간 계산: 시작일시와 종료일시를 선택/입력하면 총 근무시간을 1분 단위로 정확히 계산합니다.
                GuiControl, SSOKCalc:, SSOK_CalcPrompt1, 시작시간 (일시 선택):
                GuiControl, SSOKCalc:, SSOK_CalcPrompt2, 종료시간 (일시 선택):
            }
            else if (SSOK_CalcMode = "bid")
            {
                GuiControl, SSOKCalc:Hide, SSOK_CalcInput1
                GuiControl, SSOKCalc:Show, SSOK_CalcBid_Date
                GuiControl, SSOKCalc:Move, SSOK_CalcBid_Date, x12 y146 w262 h42
                GuiControl, SSOKCalc:Show, SSOK_CalcInput2
                Gui, SSOKCalc:Font, s13 bold c173F52, Malgun Gothic
                GuiControl, SSOKCalc:Font, SSOK_CalcInput2
                GuiControl, SSOKCalc:Move, SSOK_CalcInput2, x286 y146 w262 h42

                GuiControl, SSOKCalc:, SSOK_CalcHelp, 입찰공고: 공고일·마감일 불산입 / 3일(순수 평일), 5일·7일 등(공휴일 포함, 말일 순연)
                GuiControl, SSOKCalc:, SSOK_CalcPrompt1, 입찰공고일:
                GuiControl, SSOKCalc:, SSOK_CalcPrompt2, 공고 기간 (예: 5일 또는 3일):
                GuiControlGet, vIn2, SSOKCalc:, SSOK_CalcInput2
                if (Trim(vIn2) = "")
                    GuiControl, SSOKCalc:, SSOK_CalcInput2, 5일
            }
        }
    }

    if (SSOK_CalcMode != "budget")
        GuiControl, SSOKCalc:+Redraw, SSOK_CalcCalculateBtn
    else
    {
        GuiControl, SSOKCalc:+Redraw, SSOK_CalcBudgetLabel
        GuiControl, SSOKCalc:+Redraw, SSOK_CalcBudgetBtn1
        GuiControl, SSOKCalc:+Redraw, SSOK_CalcBudgetBtn2
        GuiControl, SSOKCalc:+Redraw, SSOK_CalcBudgetBtn3
        GuiControl, SSOKCalc:+Redraw, SSOK_CalcBudgetBtn4
        GuiControl, SSOKCalc:+Redraw, SSOK_CalcBudgetBtn5
    }
    GuiControl, SSOKCalc:+Redraw, SSOK_CalcCopyBtn
    GuiControl, SSOKCalc:+Redraw, SSOK_CalcResultLabel
    GuiControl, SSOKCalc:+Redraw, SSOK_CalcResult

    ; 3. 입력값이 있고 해당 모드에 부합하면 즉시 다시 계산
    if (SSOK_CalcMode = "date" || SSOK_CalcMode = "age" || SSOK_CalcMode = "bid" || SSOK_CalcMode = "workday")
    {
        Gosub, SSOK_CalcCalculate
    }
    else
    {
        GuiControlGet, curIn1, SSOKCalc:, SSOK_CalcInput1
        curIn1 := Trim(curIn1)
        if (curIn1 != "")
        {
            if (SSOK_CalcMode = "expr" || SSOK_CalcMode = "budget" || SSOK_CalcMode = "vat")
                Gosub, SSOK_CalcCalculate
        }
    }

    ; 근무시간 모드에서는 항상 결과창 폰트를 표준 폰트로 유지
    if (SSOK_CalcMode = "workday")
        Gui, SSOKCalc:Font, s10 norm c006C73, Malgun Gothic

    if (SSOK_CalcMode != "date" && SSOK_CalcMode != "age" && SSOK_CalcMode != "bid" && SSOK_CalcMode != "workday")
        GuiControl, SSOKCalc:Focus, SSOK_CalcInput1
    else if (SSOK_CalcMode = "workday")
        GuiControl, SSOKCalc:Focus, SSOK_CalcWork_Start
return

SSOK_CalcUpdateModeTabs:
    activeIdx := (SSOK_CalcMode = "expr") ? 1 : (SSOK_CalcMode = "date") ? 2 : (SSOK_CalcMode = "age") ? 3 : (SSOK_CalcMode = "workday") ? 4 : (SSOK_CalcMode = "bid") ? 5 : (SSOK_CalcMode = "budget") ? 6 : (SSOK_CalcMode = "vat") ? 7 : (SSOK_CalcMode = "procure") ? 8 : 9
    tabNamesList := ["계산기", "날짜·요일", "나이.퇴직", "근무시간", "입찰공고", "예산 산출내역", "VAT 계산", "조달수수료", "경력기간"]
    Loop, 9
    {
        tIdx := A_Index
        tName := tabNamesList[tIdx]
        if (tIdx = activeIdx)
        {
            GuiControl, SSOKCalc:, SSOK_CalcTab%tIdx%, 1
            GuiControl, SSOKCalc:Text, SSOK_CalcTab%tIdx%, % "● " . tName
        }
        else
        {
            GuiControl, SSOKCalc:, SSOK_CalcTab%tIdx%, 0
            GuiControl, SSOKCalc:Text, SSOK_CalcTab%tIdx%, %tName%
        }
    }
return

SSOK_CalcModeExpression:
    SSOK_CalcMode := "expr"
    Gosub, SSOK_CalcApplyModeUI
return

SSOK_CalcModeDate:
    SSOK_CalcMode := "date"
    Gosub, SSOK_CalcApplyModeUI
return

SSOK_CalcModeAge:
    SSOK_CalcMode := "age"
    Gosub, SSOK_CalcApplyModeUI
return

SSOK_CalcModeWorkday:
    SSOK_CalcMode := "workday"
    Gosub, SSOK_CalcApplyModeUI
return

SSOK_CalcModeBid:
    SSOK_CalcMode := "bid"
    Gosub, SSOK_CalcApplyModeUI
return

SSOK_CalcModeBudget:
    SSOK_CalcMode := "budget"
    Gosub, SSOK_CalcApplyModeUI
return

SSOK_CalcModeVat:
    SSOK_CalcMode := "vat"
    Gosub, SSOK_CalcApplyModeUI
return

SSOK_CalcModeProcure:
    SSOK_CalcMode := "procure"
    Gosub, SSOK_CalcApplyModeUI
    GuiControl, SSOKCalc:Focus, SSOK_CalcInput1
return

SSOK_CalcModeCareer:
    SSOK_CalcMode := "career"
    Gosub, SSOK_CalcApplyModeUI
return

SSOK_CalcProcureTypeChanged:
    Gui, SSOKCalc:Submit, NoHide
    GuiControl, SSOKCalc:Text, SSOK_CalcProcureRad1, % SSOK_CalcProcureRad1 ? "● 내자구매 총액계약" : "내자구매 총액계약"
    GuiControl, SSOKCalc:Text, SSOK_CalcProcureRad2, % SSOK_CalcProcureRad2 ? "● 종합쇼핑몰 일반 물품" : "종합쇼핑몰 일반 물품"
    if (SSOK_CalcMode = "procure")
        SetTimer, SSOK_CalcLiveCalculate, -500
return
SSOK_CareerSelectionChanged:
    if (SSOK_CalcMode != "career")
        return

    if !RegExMatch(A_GuiControl, "(\d+)$", m)
        return
    idx := m1 + 0

    ; 실제 CheckBox의 체크 상태를 읽습니다.
    GuiControlGet, checked, SSOKCalc:, %A_GuiControl%
    SSOK_CareerSelected[idx] := (checked = 1)

    SetTimer, SSOK_CareerRateCalcTimer, -500
return

SSOK_CareerDateChanged:
    if (SSOK_CalcMode = "career")
        SetTimer, SSOK_CareerRateCalcTimer, -500
return

SSOK_CareerRateChanged:
    if (SSOK_CalcMode = "career")
    {
        ; 숫자를 직접 입력하는 동안에는 값을 덮어쓰지 않습니다.
        ; 입력이 끝난 뒤 500ms 후 한 번만 계산합니다.
        SetTimer, SSOK_CareerRateCalcTimer, Off
        SetTimer, SSOK_CareerRateCalcTimer, -500
    }
return

SSOK_CareerRateCalcTimer:
    if (SSOK_CalcMode = "career")
        Gosub, SSOK_CareerCalculate
return

SSOK_CareerInitialCalculate:
    if (SSOK_CalcMode = "career")
        Gosub, SSOK_CareerCalculate
return

SSOK_CareerCalculate:
    if (SSOK_CalcMode != "career")
        return

    ; 현재 화면의 DateTime/Edit/CheckBox 값을 AHK v변수에 확정
    Gui, SSOKCalc:Submit, NoHide

    ; 날짜와 인정률은 Submit으로 확정된 v변수에서 읽습니다.
    totalStdDays := 0
    totalCalendarDays := 0
    totalWeekdays := 0
    totalWeekends := 0
    totalRecognizedCalendarDays := 0
    totalMonths := 0
    selectedPeriods := []
    ; v52: Create row state objects before writing indexed values.
    ; AHK v1 does not turn an empty variable into an object on indexed assignment.
    SSOK_CareerValid := {}
    SSOK_CareerOverlap := {}
    SSOK_CareerD1 := {}
    SSOK_CareerD2 := {}
    SSOK_CareerRateValue := {}
    resultText := "[경력기간 계산 결과]`n`n"
    hasOverlap := false

    ; 1. 날짜와 인정률 수집
    Loop, 10
    {
        idx := A_Index
        SSOK_CareerValid[idx] := false
        SSOK_CareerOverlap[idx] := false
        SSOK_CareerD1[idx] := ""
        SSOK_CareerD2[idx] := ""

        startControl := "SSOK_CareerStart" . idx
        endControl := "SSOK_CareerEnd" . idx
        rateControl := "SSOK_CareerRate" . idx
        ymdControl := "SSOK_CareerYMD" . idx
        useControl := "SSOK_CareerUse" . idx
        GuiControlGet, checked, SSOKCalc:, %useControl%
        SSOK_CareerSelected[idx] := (checked = 1)

        ; DateTime Picker의 실제 선택 날짜를 직접 읽습니다.
        startDate := SSOK_CareerReadDateControl(startControl, careerDefaultStarts[idx])
        endDate := SSOK_CareerReadDateControl(endControl, careerDefaultEnds[idx])

        ; 인정률은 실제 Edit 컨트롤의 현재 텍스트를 우선 읽습니다.
        GuiControlGet, rateText, SSOKCalc:, %rateControl%
        if (rateText = "")
        {
            GuiControlGet, rateHwnd, SSOKCalc:Hwnd, %rateControl%
            if (rateHwnd)
                ControlGetText, rateText,, ahk_id %rateHwnd%
        }

        if (startDate = "" || endDate = "")
        {
            SSOK_CareerSetYMD(idx, "날짜 확인", true)
            continue
        }

        if (startDate > endDate)
        {
            SSOK_CareerSetYMD(idx, "시작일 > 종료일", true)
            continue
        }

        rateText := RegExReplace(Trim(rateText), "[^0-9]")
        if (rateText = "")
            rate := 100
        else
            rate := rateText + 0

        if (rate < 0)
            rate := 0
        if (rate > 100)
            rate := 100

        ; 사용자가 입력한 인정률을 그대로 유지합니다.
        ; 범위 밖 숫자만 내부 계산값에서 0~100으로 제한합니다.

        SSOK_CareerD1[idx] := startDate
        SSOK_CareerD2[idx] := endDate
        SSOK_CareerRateValue[idx] := rate
        SSOK_CareerValid[idx] := true

        p := {"index": idx, "start": startDate, "end": endDate, "rate": rate}
        if (SSOK_CareerSelected[idx])
            selectedPeriods.Push(p)
    }

    ; 2. 선택된 기간의 Start~End 교차 검증
    selectedCount := selectedPeriods.Length()
    Loop, %selectedCount%
    {
        i := A_Index
        p1 := selectedPeriods[i]

        Loop, %selectedCount%
        {
            j := A_Index
            if (j <= i)
                continue

            p2 := selectedPeriods[j]

            if (p1.start <= p2.end && p2.start <= p1.end)
            {
                SSOK_CareerOverlap[p1.index] := true
                SSOK_CareerOverlap[p2.index] := true
                hasOverlap := true
            }
        }
    }

    ; 3. 각 행의 인정경력을 표시하기 전에 1~10번 결과칸을 모두 표시
    Loop, 10
    {
        SSOK_CareerShowYMD(A_Index)
    }

    Loop, 10
    {
        idx := A_Index
        ymdControl := "SSOK_CareerYMD" . idx

        if (!SSOK_CareerSelected[idx])
        {
            SSOK_CareerSetYMD(idx, "0년 0월 0일", false)
            continue
        }

        if (!SSOK_CareerValid[idx])
        {
            continue
        }

        d1 := SSOK_CareerD1[idx]
        d2 := SSOK_CareerD2[idx]
        rate := SSOK_CareerRateValue[idx]

        calendarDays := SSOK_CareerDaysInclusive(d1, d2)
        if (calendarDays <= 0)
        {
            SSOK_CareerSetYMD(idx, "계산 오류", true)
            continue
        }

        ymd := SSOK_CareerCalcYMD(d1, d2)
        stdDays := SSOK_CareerYMDTo360Days(ymd)
        if (stdDays <= 0)
            stdDays := calendarDays

        recognizedStdDays := Floor(stdDays * rate / 100)
        if (calendarDays = 1 && rate > 0)
            recognizedStdDays := 1

        recognizedYMD := SSOK_Career360DaysToYMD(recognizedStdDays)

        if (SSOK_CareerOverlap[idx])
            displayYMD := "중복 / " . recognizedYMD
        else
            displayYMD := recognizedYMD

        ; 1번→YMD1 ... 10번→YMD10
        ; 색상과 텍스트를 한 함수에서 동시에 적용합니다.
        SSOK_CareerSetYMD(idx, displayYMD, SSOK_CareerOverlap[idx])


        resultText .= idx . ". " . d1 . " ~ " . d2 . " | 인정률 " . rate . " | " . displayYMD . "`n"
    }

    ; 4. 선택된 각 행의 인정경력을 각각 합산
    ; 중요: 기간을 하나로 병합하면서 최고 인정률을 적용하면
    ; 서로 다른 인정률(예: 90% + 100%)에서 합계가 틀어집니다.
    ; 따라서 각 선택 행을 독립적으로 계산하여 합산합니다.
    Loop, %selectedCount%
    {
        p := selectedPeriods[A_Index]
        idx := p.index

        ; 서로 겹치는 선택 기간은 중복 계산을 방지하기 위해 합계에서 제외
        if (SSOK_CareerOverlap[idx])
            continue

        d1 := p.start
        d2 := p.end
        rate := p.rate

        calendarDays := SSOK_CareerDaysInclusive(d1, d2)
        ymd := SSOK_CareerCalcYMD(d1, d2)
        stdDays := SSOK_CareerYMDTo360Days(ymd)
        if (stdDays <= 0)
            stdDays := calendarDays

        recognizedStdDays := Floor(stdDays * rate / 100)
        if (calendarDays = 1 && rate > 0)
            recognizedStdDays := 1

        weekdays := SSOK_CareerWeekdays(d1, calendarDays)
        weekends := calendarDays - weekdays
        recognizedCalendarDays := Floor(calendarDays * rate / 100)
        if (calendarDays = 1 && rate > 0)
            recognizedCalendarDays := 1

        totalStdDays += recognizedStdDays
        totalCalendarDays += calendarDays
        totalWeekdays += weekdays
        totalWeekends += weekends
        totalRecognizedCalendarDays += recognizedCalendarDays
    }

    totalMonths := Floor(totalStdDays / 30)
    totalYMD := SSOK_Career360DaysToYMD(totalStdDays)

    ; 5. 합계 표시
    GuiControl, SSOKCalc:Show, SSOK_CareerTotalYMD
    GuiControl, SSOKCalc:Show, SSOK_CareerTotalMonths
    GuiControl, SSOKCalc:Show, SSOK_CareerTotalDays
    totalMonthsText := "총 인정개월: " . SSOK_CalcAddCommas(totalMonths) . "개월"
    totalDaysText := "총 " . SSOK_CalcAddCommas(totalCalendarDays) . "일 (평일 " . SSOK_CalcAddCommas(totalWeekdays) . "일 / 주말 " . SSOK_CalcAddCommas(totalWeekends) . "일) / 인정일수 " . SSOK_CalcAddCommas(totalRecognizedCalendarDays) . "일"

    GuiControl, SSOKCalc:, SSOK_CareerTotalYMD, %totalYMD%
    GuiControl, SSOKCalc:, SSOK_CareerTotalMonths, %totalMonthsText%
    GuiControl, SSOKCalc:, SSOK_CareerTotalDays, %totalDaysText%
    GuiControl, SSOKCalc:+Redraw, SSOK_CareerTotalYMD
    GuiControl, SSOKCalc:+Redraw, SSOK_CareerTotalMonths
    GuiControl, SSOKCalc:+Redraw, SSOK_CareerTotalDays

    ; 6. 중복 경고
    if (hasOverlap)
    {
        GuiControl, SSOKCalc:+cRed, SSOK_CareerWarnText
        GuiControl, SSOKCalc:, SSOK_CareerWarnText, [경고] 선택된 경력기간에 중복/겹침이 있습니다. 중복 날짜는 한 번만 합산했습니다.
    }
    else if (selectedCount > 0)
    {
        GuiControl, SSOKCalc:+c0078D7, SSOK_CareerWarnText
        GuiControl, SSOKCalc:, SSOK_CareerWarnText, [정상] 선택된 경력기간에 중복이 없습니다.
    }
    else
    {
        GuiControl, SSOKCalc:+c777777, SSOK_CareerWarnText
        GuiControl, SSOKCalc:, SSOK_CareerWarnText, 선택된 경력기간이 없습니다.
    }
    GuiControl, SSOKCalc:+Redraw, SSOK_CareerWarnText

    if (selectedCount = 0)
        resultText .= "`n선택된 경력기간이 없습니다. 각 행의 선택 버튼을 눌러 인정할 경력을 지정하세요."
    else
    {
        resultText .= "`n[합계]`n"
        resultText .= "- 총 근무년한: " . totalYMD . "`n"
        resultText .= "- 총 인정개월: " . SSOK_CalcAddCommas(totalMonths) . "개월`n"
        resultText .= "- 총 일수: " . SSOK_CalcAddCommas(totalCalendarDays) . "일`n"
        resultText .= "- 평일: " . SSOK_CalcAddCommas(totalWeekdays) . "일 / 주말: " . SSOK_CalcAddCommas(totalWeekends) . "일`n"
        resultText .= "- 인정일수: " . SSOK_CalcAddCommas(totalRecognizedCalendarDays) . "일"
    }

    SSOK_CareerResultText := resultText
return

SSOK_MergeCareerPeriods(periods)
{
    merged := []
    n := periods.Length()
    if (n = 0)
        return merged

    sorted := []
    for _, p in periods
        sorted.Push({"start": p.start, "end": p.end, "rate": p.rate})

    Loop, %n%
    {
        i := A_Index
        Loop, % n - i
        {
            j := A_Index
            if (sorted[j].start > sorted[j+1].start)
            {
                tmp := sorted[j]
                sorted[j] := sorted[j+1]
                sorted[j+1] := tmp
            }
        }
    }

    curr := {"start": sorted[1].start, "end": sorted[1].end, "rate": sorted[1].rate}

    Loop, % n - 1
    {
        nextP := sorted[A_Index + 1]

        if (nextP.start <= SSOK_CareerNextDate(curr.end))
        {
            if (nextP.end > curr.end)
                curr.end := nextP.end
            if (nextP.rate > curr.rate)
                curr.rate := nextP.rate
        }
        else
        {
            merged.Push(curr)
            curr := {"start": nextP.start, "end": nextP.end, "rate": nextP.rate}
        }
    }

    merged.Push(curr)
    return merged
}


SSOK_CareerWeekdays(startDate, totalDays)
{
    startDate := RegExReplace(startDate, "[^0-9]", "")
    if (StrLen(startDate) < 8 || totalDays <= 0)
        return 0

    currentDate := SubStr(startDate, 1, 8) . "000000"
    weekdays := 0

    Loop, %totalDays%
    {
        FormatTime, wday, %currentDate%, WDay

        ; 1=일요일, 7=토요일
        if (wday != 1 && wday != 7)
            weekdays++

        EnvAdd, currentDate, 1, Days
        if (ErrorLevel)
            break
    }

    return weekdays
}

SSOK_CareerNextDate(date8)
{
    dt := SubStr(date8, 1, 8) . "000000"
    EnvAdd, dt, 1, Days
    return SubStr(dt, 1, 8)
}

SSOK_CareerShowYMD(idx)
{
    ctrl := "SSOK_CareerYMD" . idx
    GuiControl, SSOKCalc:Show, %ctrl%
}

SSOK_CareerSetYMD(idx, value, isRed := false)
{
    ; Use the named GUI control directly; no unchecked DLL call / early return.
    ctrl := "SSOK_CareerYMD" . idx
    color := isRed ? "+cRed" : "+c173F52"
    GuiControl, SSOKCalc:%color%, %ctrl%
    GuiControl, SSOKCalc:, %ctrl%, %value%
    GuiControl, SSOKCalc:Show, %ctrl%
    GuiControl, SSOKCalc:+Redraw, %ctrl%
}


SSOK_CareerReadDateControl(controlName, fallbackRaw := "")
{
    GuiControlGet, hCtrl, SSOKCalc:Hwnd, %controlName%
    if (hCtrl)
    {
        ; DTM_GETSYSTEMTIME (WM_USER + 1)
        VarSetCapacity(st, 16, 0)
        SendMessage, 0x1001, 0, &st,, ahk_id %hCtrl%
        result := ErrorLevel

        ; GDT_VALID = 0
        if (result = 0)
        {
            year := NumGet(st, 0, "UShort")
            month := NumGet(st, 2, "UShort")
            day := NumGet(st, 6, "UShort")

            if (year >= 1000 && month >= 1 && month <= 12 && day >= 1 && day <= 31)
                return Format("{:04}{:02}{:02}", year, month, day)
        }

        ; DateTime 표시 문자열도 보조적으로 확인
        ControlGetText, visible,, ahk_id %hCtrl%
        parsed := SSOK_CareerNormalizeDate(visible)
        if (parsed != "")
            return parsed
    }

    parsed := SSOK_CareerNormalizeDate(fallbackRaw)
    return parsed
}


SSOK_CareerNormalizeDate(raw)
{
    raw := Trim(raw)
    if (raw = "")
        return ""

    ; 표시 문자열에서 숫자만 추출하여 YYYYMMDD를 만듭니다.
    digits := RegExReplace(raw, "[^0-9]", "")
    if (StrLen(digits) < 8)
        return ""

    date8 := SubStr(digits, 1, 8)

    ; YYYYMMDD 8자리인지 확인
    if !RegExMatch(date8, "^\d{8}$")
        return ""

    y := SubStr(date8, 1, 4) + 0
    m := SubStr(date8, 5, 2) + 0
    d := SubStr(date8, 7, 2) + 0

    if (y < 1000 || m < 1 || m > 12 || d < 1 || d > 31)
        return ""

    return date8
}

SSOK_CareerCalcYMD(a, b)
{
    startDT := SubStr(a, 1, 8) . "000000"
    endDT := SubStr(b, 1, 8) . "000000"

    ; 종료일 포함: 종료일 다음날을 기준으로 계산

EnvAdd, endDT, 1, Days
    if (ErrorLevel)
        return "0년 0월 0일"

    y1 := SubStr(startDT, 1, 4) + 0
    m1 := SubStr(startDT, 5, 2) + 0
    d1 := SubStr(startDT, 7, 2) + 0

    y2 := SubStr(endDT, 1, 4) + 0
    m2 := SubStr(endDT, 5, 2) + 0
    d2 := SubStr(endDT, 7, 2) + 0

    if (d2 < d1)
    {
        m2--
        if (m2 < 1)
        {
            m2 := 12
            y2--
        }

        if (m2 = 2)
        {
            leap := (Mod(y2, 4) = 0 && (Mod(y2, 100) != 0 || Mod(y2, 400) = 0))
            d2 += leap ? 29 : 28
        }
        else if (m2 = 4 || m2 = 6 || m2 = 9 || m2 = 11)
            d2 += 30
        else
            d2 += 31
    }

    diffD := d2 - d1

    if (m2 < m1)
    {
        m2 += 12
        y2--
    }

    diffM := m2 - m1
    diffY := y2 - y1

    return diffY . "년 " . diffM . "월 " . diffD . "일"
}

SSOK_CareerYMDTo360Days(ymd)
{
    if !RegExMatch(ymd, "([0-9]+)년\s*([0-9]+)월\s*([0-9]+)일", m)
        return 0
    return (m1 + 0) * 360 + (m2 + 0) * 30 + (m3 + 0)
}

SSOK_Career360DaysToYMD(days)
{
    days := Floor(days)
    if (days < 0)
        days := 0

    y := Floor(days / 360)
    rem := Mod(days, 360)
    mo := Floor(rem / 30)
    d := Mod(rem, 30)

    return y . "년 " . mo . "월 " . d . "일"
}

SSOK_CareerCopy:
    if (SSOK_CareerResultText != "")
    {
        Clipboard := SSOK_CareerResultText
        ToolTip, 경력 결과를 클립보드에 복사했습니다.
        SetTimer, SSOK_CalcRemoveToolTip, -900
    }
return

SSOK_CalcCopyResult:
    Gui, SSOKCalc:Submit, NoHide
    if (SSOK_CalcResult != "")
    {
        Clipboard := SSOK_CalcResult
        ToolTip, 결과를 클립보드에 복사했습니다.
        SetTimer, SSOK_CalcRemoveToolTip, -900
    }
return

SSOK_CalcRemoveToolTip:
    ToolTip
return

SSOK_CalcPrecisionChanged:
    Gui, SSOKCalc:Submit, NoHide
    SSOK_CalcPrecision := SSOK_CalcRadPrec4 ? 4 : SSOK_CalcRadPrec2 ? 3 : SSOK_CalcRadPrec1 ? 2 : 1
    if (SSOK_CalcMode = "expr")
        SetTimer, SSOK_CalcLiveCalculate, -500
return

SSOK_CalcShowPrecision:
    SSOK_CalcSetPrecisionVisible(true)
return

SSOK_CalcHidePrecision:
    SSOK_CalcSetPrecisionVisible(false)
return

SSOK_CalcSetPrecisionVisible(show)
{
    cmd := show ? "Show" : "Hide"
    GuiControl, SSOKCalc:%cmd%, SSOK_CalcPrecisionLabel
    GuiControl, SSOKCalc:%cmd%, SSOK_CalcRadPrec0
    GuiControl, SSOKCalc:%cmd%, SSOK_CalcRadPrec1
    GuiControl, SSOKCalc:%cmd%, SSOK_CalcRadPrec2
    GuiControl, SSOKCalc:%cmd%, SSOK_CalcRadPrec4
}

SSOK_CalcInput1Changed:
    if (SSOK_CalcFormatting)
        return
    SetTimer, SSOK_CalcLiveCalculate, -500
    if (SSOK_CalcMode = "date" || SSOK_CalcMode = "age" || SSOK_CalcMode = "workday" || SSOK_CalcMode = "bid")
        return

    GuiControlGet, curVal, SSOKCalc:, SSOK_CalcInput1
    if (curVal = "" || !RegExMatch(curVal, "\d"))
        return

    ; 한글 입력 중에는 입력란과 커서를 건드리지 않음
    if (SSOK_CalcMode = "expr" && RegExMatch(curVal, "[ㄱ-ㅎㅏ-ㅣ가-힣]"))
        return


    ; 커서 위치 및 커서 앞 숫자 개수 보존
    selStart := 0, selEnd := 0
    if (SSOK_CalcInput1Hwnd)
        DllCall("SendMessage", "Ptr", SSOK_CalcInput1Hwnd, "UInt", 0x00B0, "UIntP", selStart, "UIntP", selEnd)

    subBefore := SubStr(curVal, 1, selStart)
    digitsBefore := StrLen(RegExReplace(subBefore, "[^0-9]", ""))

    newVal := SSOK_CalcFormatInputAmount(curVal)
    if (newVal != curVal)
    {
        SSOK_CalcFormatting := true
        GuiControl, SSOKCalc:, SSOK_CalcInput1, %newVal%

        ; 새 커서 위치 복원
        newLen := StrLen(newVal)
        newCaret := 0
        dCount := 0
        Loop, %newLen%
        {
            c := SubStr(newVal, A_Index, 1)
            if (c ~= "[0-9]")
                dCount++
            if (dCount = digitsBefore)
            {
                newCaret := A_Index
                break
            }
        }
        if (digitsBefore = 0)
            newCaret := 0
        else if (dCount < digitsBefore)
            newCaret := newLen

        if (SSOK_CalcInput1Hwnd)
            DllCall("SendMessage", "Ptr", SSOK_CalcInput1Hwnd, "UInt", 0x00B1, "UInt", newCaret, "UInt", newCaret)
        SSOK_CalcFormatting := false
    }
return

SSOK_CalcLiveCalculate:
    if (SSOK_CalcMode = "career")
        return
    GuiControlGet, liveInputHwnd, SSOKCalc:Hwnd, SSOK_CalcInput1
    if (!liveInputHwnd || !DllCall("IsWindow", "Ptr", liveInputHwnd))
        return
    SSOK_CalcLiveUpdating := true
    Gosub, SSOK_CalcCalculate
    SSOK_CalcLiveUpdating := false
return

SSOK_CalcDatePickChanged:
    SetTimer, SSOK_CalcLiveCalculate, -500
return

SSOK_CalcCalculate:
    Gui, SSOKCalc:Submit, NoHide
    SSOK_CalcPrecision := SSOK_CalcRadPrec4 ? 4 : SSOK_CalcRadPrec2 ? 3 : SSOK_CalcRadPrec1 ? 2 : 1
    GuiControlGet, in1, SSOKCalc:, SSOK_CalcInput1
    GuiControlGet, in2, SSOKCalc:, SSOK_CalcInput2
    in1 := Trim(in1, " `t`r`n")
    in2 := Trim(in2, " `t`r`n")

    if (SSOK_CalcMode = "date")
    {
        FormatTime, in1, %SSOK_CalcDate_Start%, yyyy-MM-dd
    }
    else if (SSOK_CalcMode = "age")
    {
        FormatTime, in1, %SSOK_CalcAge_Birth%, yyyy-MM-dd
        FormatTime, in2, %SSOK_CalcAge_Ref%, yyyy-MM-dd
    }
    else if (SSOK_CalcMode = "bid")
    {
        FormatTime, in1, %SSOK_CalcBid_Date%, yyyy-MM-dd
    }
    else if (SSOK_CalcMode = "workday")
    {
        FormatTime, in1, %SSOK_CalcWork_Start%, yyyy-MM-dd HH:mm
        FormatTime, in2, %SSOK_CalcWork_End%, yyyy-MM-dd HH:mm
    }

    if (in1 = "" && in2 = "")
    {
        SSOK_CalcSetResult("값을 입력하세요.")
        return
    }

    result := ""

    ; 1. 입찰공고 모드
    if (SSOK_CalcMode = "bid")
    {
        term := (in2 != "") ? in2 : "5일"
        query := in1 . ", " . term
        result := SSOK_CalcBid(query)
    }
    ; 2. 만나이 모드
    else if (SSOK_CalcMode = "age")
    {
        query := (in2 != "") ? (in1 . ", " . in2) : in1
        result := SSOK_CalcAge(query)
    }
    ; 3. 근무일 모드
    else if (SSOK_CalcMode = "workday")
    {
        result := SSOK_CalcWorkHours(in1, in2)
    }
    ; 4. 달력·기간 모드
    else if (SSOK_CalcMode = "date")
    {
        GuiControlGet, vRate, SSOKCalc:, SSOK_CalcRate
        result := SSOK_CalcDate(in1, in2, vRate)
    }
    ; 5. 예산 산출내역 모드
    else if (SSOK_CalcMode = "budget")
    {
        cat := (SSOK_CalcBudgetCat != "") ? SSOK_CalcBudgetCat : "교육운영비"
        result := SSOK_CalcGetBudgetBreakdown(cat, in1, autoFormula)
        numStr := RegExReplace(in1, "[^0-9]", "")
        amt := Round(numStr + 0)
        if (amt < 1000 && amt > 0)
            amt := amt * 1000
        else if (amt >= 1000)
            amt := Round(amt / 1000) * 1000
        if (amt > 0 && !SSOK_CalcLiveUpdating)
            GuiControl, SSOKCalc:, SSOK_CalcInput1, % SSOK_CalcAddCommas(amt)
    }
    ; 6. VAT 계산 모드
    else if (SSOK_CalcMode = "vat")
    {
        result := SSOK_CalcVat(in1)
    }
    ; 7. 조달수수료 모드
    else if (SSOK_CalcMode = "procure")
    {
        procureType := SSOK_CalcProcureRad2 ? 2 : 1
        result := SSOK_CalcProcure(in1, procureType)
    }
    ; 7. 수식 계산 모드
    else
    {
        input := in1
        cleanFormula := ""
        val := SSOK_CalcExpression(input, cleanFormula)
        if (val != "" && val ~= "^-?[0-9]+(\.[0-9]+)?$")
        {
            formattedVal := SSOK_CalcFormatNumber(val + 0)
            if RegExMatch(cleanFormula, "[\+\*/]|(?<!^)\-")
            {
                formattedFormula := SSOK_CalcFormatFormula(cleanFormula)
                result := formattedFormula . " = " . formattedVal
            }
            else
                result := formattedVal
        }
        else
            result := val
    }

    SSOK_CalcSetResult(result)
return

SSOK_CalcSetResult(result)
{
    global SSOK_CalcResult, SSOK_CalcResultHwnd
    if (result = "")
        result := "계산 결과가 없습니다. 입력값을 확인하세요."

    result := StrReplace(result, "`r`n", "`n")
    result := StrReplace(result, "`n", "`r`n")

    SSOK_CalcResult := result
    GuiControl, SSOKCalc:, SSOK_CalcResult, %result%
    GuiControl, SSOKCalc:Text, SSOK_CalcResult, %result%
    if (SSOK_CalcResultHwnd)
        DllCall("user32\SetWindowText", "Ptr", SSOK_CalcResultHwnd, "Str", result)
    GuiControl, SSOKCalc:+Redraw, SSOK_CalcResult
}

SSOK_CalcBudgetBtnClick:
    GuiControlGet, in1, SSOKCalc:, SSOK_CalcInput1
    btn := A_GuiControl
    cat := (btn = "SSOK_CalcBudgetBtn1") ? "교육운영비"
        : (btn = "SSOK_CalcBudgetBtn2") ? "운영수당"
        : (btn = "SSOK_CalcBudgetBtn3") ? "일반수용비"
        : (btn = "SSOK_CalcBudgetBtn4") ? "업무추진비"
        : "비품비"
    SSOK_CalcBudgetCat := cat
    res := SSOK_CalcGetBudgetBreakdown(cat, in1, autoFormula)
    numStr := RegExReplace(in1, "[^0-9]", "")
    amt := Round(numStr + 0)
    if (amt < 1000 && amt > 0)
        amt := amt * 1000
    else if (amt >= 1000)
        amt := Round(amt / 1000) * 1000
    if (amt > 0)
        GuiControl, SSOKCalc:, SSOK_CalcInput1, % SSOK_CalcAddCommas(amt)
    SSOK_CalcSetResult(res)
return
SSOK_CalcExpression(input, ByRef cleanFormula := "")
{
    s := Trim(input)

    ; 곱하기/나누기 기호 및 괄호/쉼표 정돈
    s := StrReplace(s, "×", "*")
    s := StrReplace(s, "÷", "/")
    s := StrReplace(s, "[", "(")
    s := StrReplace(s, "]", ")")
    s := StrReplace(s, "{", "(")
    s := StrReplace(s, "}", ")")
    s := StrReplace(s, ",", "")

    ; 숫자와 숫자 사이의 x/X 를 곱하기 * 로 변환
    s := RegExReplace(s, "(?i)(?<=[\d)가-힣])\s*x\s*(?=[\d.(십백천만억])", "*")

    ; 한글 단위가 붙은 피연산자를 숫자로 변환
    s := SSOK_CalcNormalizeKoreanAmounts(s)
    if (s = "__ERROR__")
        return "수식을 확인하세요."


    ; 단위 및 불필요 문자 제거
    s := RegExReplace(s, "[^0-9\.\+\-\*/\(\)=]", "")

    ; 등호(=) 제거
    s := StrReplace(s, "=")

    ; 연속 부호 정규화
    s := StrReplace(s, "--", "+")
    s := StrReplace(s, "+-", "-")
    s := StrReplace(s, "-+", "-")
    s := StrReplace(s, "++", "+")

    if (s = "")
        return "수식을 입력하세요."

    openCnt := 0
    closeCnt := 0
    Loop, Parse, s
    {
        if (A_LoopField = "(")
            openCnt++
        else if (A_LoopField = ")")
            closeCnt++
    }

    if (openCnt != closeCnt)
    {
        s := StrReplace(s, "(", "")
        s := StrReplace(s, ")", "")
    }

    cleanFormula := s

    v := SSOK_CalcParseExpression(s)
    if (v = "__ERROR__")
        return "수식을 확인하세요."

    return v
}

SSOK_CalcNormalizeKoreanAmounts(s)
{
    number := "(?:\d+(?:\.\d*)?|\.\d+)"
    suffix := "(?:개월|시간|마리|차례|일|명|개|회|주|월|년|분|초|건|대|매|장|번|곳|세|점|권|병|통|잔|팩|쌍|원)"
    normalized := ""
    pos := 1
    while RegExMatch(s, "O)[+\-*/()=]|[^+\-*/()=]+", token, pos)
    {
        operand := token.Value()
        pos := token.Pos() + token.Len()
        compact := RegExReplace(operand, "\s+", "")
        compact := RegExReplace(compact, "(?<=[0-9.십백천만억])" . suffix . "$")
        if RegExMatch(compact, "^[0-9.십백천만억]+$", amount)
            && RegExMatch(amount, "[십백천만억]")
        {
            operand := SSOK_CalcKoreanAmount(amount, number)
            if (operand = "__ERROR__")
                return operand
        }
        else if RegExMatch(compact, "^" . number . "$")
            operand := compact
        normalized .= operand
    }
    return normalized
}

SSOK_CalcKoreanAmount(amount, number)
{
    static smallUnits := {"십": 1, "백": 2, "천": 3}
    static largeUnits := {"만": 4, "억": 8}
    total := 0, group := 0, smallLimit := 4, largeLimit := 9
    hasGroup := false, precision := 0, groupPrecision := 0
    pos := 1
    while (pos <= StrLen(amount))
    {
        if !RegExMatch(amount, "O)\G(" . number . ")?([십백천만억]|$)", part, pos) || !part.Len()
            return "__ERROR__"
        coefficient := part.Value(1)
        unit := part.Value(2)
        dot := InStr(coefficient, ".")
        decimals := dot ? StrLen(coefficient) - dot : 0
        pos += part.Len()
        if (unit = "")
        {
            group += coefficient + 0
            groupPrecision := Max(groupPrecision, decimals)
            break
        }
        if smallUnits.HasKey(unit)
        {
            power := smallUnits[unit]
            if (power >= smallLimit)
                return "__ERROR__"
            group += (coefficient = "" ? 1 : coefficient + 0) * (10 ** power)
            groupPrecision := Max(groupPrecision, decimals - power)
            smallLimit := power
            hasGroup := true
        }
        else
        {
            power := largeUnits[unit]
            if (power >= largeLimit)
                return "__ERROR__"
            if (coefficient != "")
                group += coefficient + 0
            else if (!hasGroup)
                group := 1
            total += group * (10 ** power)
            precision := Max(precision, Max(groupPrecision, decimals) - power)
            group := 0, groupPrecision := 0, smallLimit := 4, largeLimit := power
            hasGroup := false
        }
    }
    value := total + group
    precision := Max(precision, groupPrecision)
    if (!precision)
        return Round(value) . ""
    return RTrim(RTrim(Format("{:." . precision . "f}", value), "0"), ".")
}


SSOK_CalcFormatFormula(expr)
{
    out := ""
    pos := 1
    while RegExMatch(expr, "O)(\d+(?:\.\d*)?|\.\d+)|([^\d.]+|\.)", m, pos)
    {
        num := m.Value(1)
        nonNum := m.Value(2)
        if (num != "")
        {
            dotPos := InStr(num, ".")
            if (dotPos)
            {
                intPart := SubStr(num, 1, dotPos - 1)
                fracPart := SubStr(num, dotPos)
                out .= (intPart = "" ? "" : SSOK_CalcAddCommas(intPart)) . fracPart
            }
            else
                out .= SSOK_CalcAddCommas(num)
        }
        else
            out .= nonNum
        if (!m || m.Len(0) <= 0)
            break
        pos := m.Pos(0) + m.Len(0)
    }
    return (out != "") ? out : expr
}

SSOK_CalcFormatInputAmount(text)
{
    ; 날짜/시간 포맷은 변환 제외 (예: 2026-09-08 08:30)
    if (RegExMatch(text, "^\s*\d{4}[-./]\d{1,2}"))
        return text
    text := RegExReplace(text, "원\s*$", "")
    cleanText := RegExReplace(text, "(?<=\d),(?=\d)", "")
    return SSOK_CalcFormatFormula(cleanText)
}

SSOK_CalcParseExpression(s)
{
    global SSOK_CalcExpr, SSOK_CalcPos
    SSOK_CalcExpr := s
    SSOK_CalcPos := 1
    v := SSOK_CalcParseAddSub()
    if (v = "__ERROR__")
        return "__ERROR__"
    if (SSOK_CalcPos <= StrLen(SSOK_CalcExpr))
        return "__ERROR__"
    return v
}

SSOK_CalcParseAddSub()
{
    global SSOK_CalcExpr, SSOK_CalcPos
    v := SSOK_CalcParseMulDiv()
    if (v = "__ERROR__")
        return "__ERROR__"
    Loop
    {
        op := SubStr(SSOK_CalcExpr, SSOK_CalcPos, 1)
        if (op != "+" && op != "-")
            break
        SSOK_CalcPos++
        r := SSOK_CalcParseMulDiv()
        if (r = "__ERROR__")
            return "__ERROR__"
        if (op = "+")
            v := v + r
        else
            v := v - r
    }
    return v
}

SSOK_CalcParseMulDiv()
{
    global SSOK_CalcExpr, SSOK_CalcPos
    v := SSOK_CalcParseUnary()
    if (v = "__ERROR__")
        return "__ERROR__"
    Loop
    {
        op := SubStr(SSOK_CalcExpr, SSOK_CalcPos, 1)
        if (op != "*" && op != "/")
            break
        SSOK_CalcPos++
        r := SSOK_CalcParseUnary()
        if (r = "__ERROR__")
            return "__ERROR__"
        if (op = "/" && r = 0)
            return "__ERROR__"
        if (op = "*")
            v := v * r
        else
            v := v / r
    }
    return v
}

SSOK_CalcParseUnary()
{
    global SSOK_CalcExpr, SSOK_CalcPos
    ch := SubStr(SSOK_CalcExpr, SSOK_CalcPos, 1)
    if (ch = "+" || ch = "-")
    {
        SSOK_CalcPos++
        v := SSOK_CalcParseUnary()
        if (v = "__ERROR__")
            return "__ERROR__"
        if (ch = "-")
            return -v
        return v
    }
    if (ch = "(")
    {
        SSOK_CalcPos++
        v := SSOK_CalcParseAddSub()
        if (SubStr(SSOK_CalcExpr, SSOK_CalcPos, 1) != ")")
            return "__ERROR__"
        SSOK_CalcPos++
        return v
    }
    startPos := SSOK_CalcPos
    dotCount := 0
    while (SSOK_CalcPos <= StrLen(SSOK_CalcExpr))
    {
        ch := SubStr(SSOK_CalcExpr, SSOK_CalcPos, 1)
        if (ch >= "0" && ch <= "9")
        {
            SSOK_CalcPos++
            continue
        }
        if (ch = ".")
        {
            dotCount++
            if (dotCount > 1)
                return "__ERROR__"
            SSOK_CalcPos++
            continue
        }
        break
    }
    if (SSOK_CalcPos = startPos)
        return "__ERROR__"
    numText := SubStr(SSOK_CalcExpr, startPos, SSOK_CalcPos - startPos)
    return numText + 0
}

SSOK_CalcFormatNumber(v)
{
    global SSOK_CalcPrecision
    ; 1=정수 반올림, 2=소수 1자리(*.1), 3=소수 2자리(*.12), 4=자동(전체 끝까지)
    if (SSOK_CalcPrecision = 1)
        return SSOK_CalcFormatFixed(v, 0)
    if (SSOK_CalcPrecision = 2)
        return SSOK_CalcFormatFixed(v, 1)
    if (SSOK_CalcPrecision = 3)
        return SSOK_CalcFormatFixed(v, 2)
    if (SSOK_CalcPrecision = 4)
        return SSOK_CalcFormatAll(v)
    return SSOK_CalcFormatFixed(v, 0)
}

SSOK_CalcFormatFixed(v, decimals)
{
    n := Round(v, decimals)
    if (decimals = 0)
        s := Round(n) . ""
    else
        s := Format("{:." . decimals . "f}", n)
    return SSOK_CalcAddCommas(s)
}

SSOK_CalcFormatAll(v)
{
    s := Round(v, 10) . ""
    if InStr(s, ".")
    {
        s := RTrim(s, "0")
        s := RTrim(s, ".")
    }
    return SSOK_CalcAddCommas(s)
}

SSOK_CalcApplyRate(ymdStr, rate)
{
    rate := RegExReplace(rate, "[^0-9.]", "") + 0
    if (rate = 0 || rate >= 100)
        return ""

    if (!RegExMatch(ymdStr, "(\d+)년\s*(\d+)월\s*(\d+)일", m))
        return ""
    y := m1 + 0, mo := m2 + 0, d := m3 + 0

    ; 교육공무원 및 공무원보수규정 경력환산율 기준 (1년=12월, 1월=30일, 일 단위 소수점 절사)
    totalDays := (y * 360) + (mo * 30) + d
    recDays := Floor(totalDays * (rate / 100))

    rY := Floor(recDays / 360)
    remDays := Mod(recDays, 360)
    rM := Floor(remDays / 30)
    rD := Mod(remDays, 30)

    rateDisplay := (Mod(rate, 1) = 0) ? Round(rate) : rate
    return "[" . rateDisplay . "% 적용시 인정률:  " . rY . "년 " . rM . "월 " . rD . "일 ]"
}

SSOK_CalcParseAmount(s)
{
    s := Trim(s)
    if RegExMatch(s, "^[0-9, \t]+원?$")
    {
        numStr := RegExReplace(s, "[^0-9]", "")
        return (numStr = "") ? 0 : (numStr + 0)
    }

    total := 0
    clean := RegExReplace(s, "[,\s원]", "")
    if RegExMatch(clean, "(\d+(?:\.\d+)?)억", m)
    {
        total += m1 * 100000000
        clean := RegExReplace(clean, "\d+(?:\.\d+)?억", "")
    }
    if RegExMatch(clean, "(\d+(?:\.\d+)?)천만", m)
    {
        total += m1 * 10000000
        clean := RegExReplace(clean, "\d+(?:\.\d+)?천만", "")
    }
    if RegExMatch(clean, "(\d+(?:\.\d+)?)백만", m)
    {
        total += m1 * 1000000
        clean := RegExReplace(clean, "\d+(?:\.\d+)?백만", "")
    }
    if RegExMatch(clean, "(\d+(?:\.\d+)?)만", m)
    {
        total += m1 * 10000
        clean := RegExReplace(clean, "\d+(?:\.\d+)?만", "")
    }
    if RegExMatch(clean, "(\d+(?:\.\d+)?)천", m)
    {
        total += m1 * 1000
        clean := RegExReplace(clean, "\d+(?:\.\d+)?천", "")
    }
    if RegExMatch(clean, "^\d+$")
    {
        total += clean + 0
    }
    return Round(total)
}

SSOK_CalcProcure(input, type := 1)
{
    amt := SSOK_CalcParseAmount(input)
    if (amt <= 0)
        return "계약(구매) 금액을 올바르게 입력하세요. (예: 30,000,000원 또는 3000만)"

    typeName := (type = 2) ? "종합쇼핑몰 일반 물품 (단가계약)" : "내자구매 총액계약"
    detailBody := ""
    feeTotal := 0

    if (type = 1) ; 내자구매 총액계약 (일반용역 포함)
    {
        if (amt <= 20000000)
        {
            feeTotal := 210000
            detailBody .= "- 적용 요율구간: 2천만 원 이하 (정액)`n"
            detailBody .= "- 산출식: 정액 210,000원`n"
        }
        else if (amt <= 50000000)
        {
            feeTotal := 530000
            detailBody .= "- 적용 요율구간: 2천만 원 초과 ~ 5천만 원 이하 (정액)`n"
            detailBody .= "- 산출식: 정액 530,000원`n"
        }
        else if (amt <= 100000000)
        {
            feeTotal := Round(amt * 0.0107)
            detailBody .= "- 적용 요율구간: 5천만 원 초과 ~ 1억 원 이하 (1.07% 정률)`n"
            detailBody .= "- 산출식: " . SSOK_CalcAddCommas(amt) . "원 × 1.07% = " . SSOK_CalcAddCommas(feeTotal) . "원`n"
        }
        else ; 1억 원 초과 (체감 적용)
        {
            detailBody .= "- 계산 방식: 1억 원 초과분 체감 적용`n`n"
            detailBody .= "[구간별 산출 내역]`n"

            ; 1억 원까지: 1.07% (1,070,000원)
            t1Fee := 1070000
            detailBody .= "- 1억 원까지 (1.07%): 100,000,000원 × 1.07% = 1,070,000원`n"
            formulaSum := "1,070,000원"
            feeTotal += t1Fee

            ; 1억 원 초과 ~ 10억 원 이하 (0.76% 체감)
            t2Amt := (amt > 1000000000) ? 900000000 : (amt - 100000000)
            t2Fee := Round(t2Amt * 0.0076)
            detailBody .= "- 1억 원 초과 ~ 10억 원 이하 (0.76%): " . SSOK_CalcAddCommas(t2Amt) . "원 × 0.76% = " . SSOK_CalcAddCommas(t2Fee) . "원`n"
            formulaSum .= " + " . SSOK_CalcAddCommas(t2Fee) . "원"
            feeTotal += t2Fee

            ; 10억 원 초과 ~ 100억 원 이하 (0.48% 체감)
            if (amt > 1000000000)
            {
                t3Amt := (amt > 10000000000) ? 9000000000 : (amt - 1000000000)
                t3Fee := Round(t3Amt * 0.0048)
                detailBody .= "- 10억 원 초과 ~ 100억 원 이하 (0.48%): " . SSOK_CalcAddCommas(t3Amt) . "원 × 0.48% = " . SSOK_CalcAddCommas(t3Fee) . "원`n"
                formulaSum .= " + " . SSOK_CalcAddCommas(t3Fee) . "원"
                feeTotal += t3Fee
            }

            ; 100억 원 초과 (0.38% 체감)
            if (amt > 10000000000)
            {
                t4Amt := amt - 10000000000
                t4Fee := Round(t4Amt * 0.0038)
                detailBody .= "- 100억 원 초과 (0.38%): " . SSOK_CalcAddCommas(t4Amt) . "원 × 0.38% = " . SSOK_CalcAddCommas(t4Fee) . "원`n"
                formulaSum .= " + " . SSOK_CalcAddCommas(t4Fee) . "원"
                feeTotal += t4Fee
            }

            detailBody .= "- 산출 합계: " . formulaSum . " = " . SSOK_CalcAddCommas(feeTotal) . "원`n"
        }
    }
    else ; 종합쇼핑몰 일반 물품 (단가계약: 일반, 3자, MAS)
    {
        if (amt <= 1000000000)
        {
            feeTotal := Round(amt * 0.0054)
            detailBody .= "- 적용 요율구간: 10억 원 이하 (0.54% 정률)`n"
            detailBody .= "- 산출식: " . SSOK_CalcAddCommas(amt) . "원 × 0.54% = " . SSOK_CalcAddCommas(feeTotal) . "원`n"
        }
        else ; 10억 원 초과 (체감 적용)
        {
            detailBody .= "- 계산 방식: 10억 원 초과분 체감 적용`n`n"
            detailBody .= "[구간별 산출 내역]`n"

            ; 10억 원까지: 0.54% (5,400,000원)
            t1Fee := 5400000
            detailBody .= "- 10억 원까지 (0.54%): 1,000,000,000원 × 0.54% = 5,400,000원`n"
            formulaSum := "5,400,000원"
            feeTotal += t1Fee

            ; 10억 원 초과 ~ 100억 원 이하 (0.47% 체감)
            t2Amt := (amt > 10000000000) ? 9000000000 : (amt - 1000000000)
            t2Fee := Round(t2Amt * 0.0047)
            detailBody .= "- 10억 원 초과 ~ 100억 원 이하 (0.47%): " . SSOK_CalcAddCommas(t2Amt) . "원 × 0.47% = " . SSOK_CalcAddCommas(t2Fee) . "원`n"
            formulaSum .= " + " . SSOK_CalcAddCommas(t2Fee) . "원"
            feeTotal += t2Fee

            ; 100억 원 초과 (0.37% 체감)
            if (amt > 10000000000)
            {
                t3Amt := amt - 10000000000
                t3Fee := Round(t3Amt * 0.0037)
                detailBody .= "- 100억 원 초과 (0.37%): " . SSOK_CalcAddCommas(t3Amt) . "원 × 0.37% = " . SSOK_CalcAddCommas(t3Fee) . "원`n"
                formulaSum .= " + " . SSOK_CalcAddCommas(t3Fee) . "원"
                feeTotal += t3Fee
            }

            detailBody .= "- 산출 합계: " . formulaSum . " = " . SSOK_CalcAddCommas(feeTotal) . "원`n"
        }
    }

    ; 국고금 관리법 제47조에 따른 10원 미만 절사
    finalFee := Floor(feeTotal / 10) * 10
    totalPay := amt + finalFee

    res := "■ 조달수수료 산출 내역 (" . typeName . ")`n`n"
    res .= "- 계약(구매)금액: " . SSOK_CalcAddCommas(amt) . "원`n"
    res .= detailBody . "`n"
    res .= "▶ 조달수수료: " . SSOK_CalcAddCommas(finalFee) . "원 (10원 미만 절사)`n"
    res .= "▶ 납부 총액(구매액+수수료): " . SSOK_CalcAddCommas(totalPay) . "원`n`n"
    res .= "※ 조달수수료는 부가가치세 면제 거래(영세율/면제) 대상입니다."
    return res
}
SSOK_CalcAddCommas(s)
{
    sign := ""
    if (SubStr(s, 1, 1) = "-")
    {
        sign := "-"
        s := SubStr(s, 2)
    }
    dot := InStr(s, ".")
    if (dot)
    {
        whole := SubStr(s, 1, dot - 1)
        frac := SubStr(s, dot)
    }
    else
    {
        whole := s
        frac := ""
    }
    if (whole = "")
        whole := "0"
    while RegExMatch(whole, "^(\d+)(\d{3})", m)
        whole := RegExReplace(whole, "^(\d+)(\d{3})", "$1,$2")
    return sign . whole . frac
}

SSOK_CalcIsValidDate(y, m, d)
{
    if (y < 1601 || y > 9999 || m < 1 || m > 12 || d < 1 || d > 31)
        return false
    test := SSOK_CalcMakeDate(y, m, d)
    FormatTime, yy, %test%, yyyy
    FormatTime, mm, %test%, M
    FormatTime, dd, %test%, d
    return (yy = y && mm = m && dd = d)
}

SSOK_CalcGetDate(s, ByRef y, ByRef m, ByRef d)
{
    dStr := SSOK_CalcParseSingleDate(s)
    if (!dStr)
        return false
    y := SubStr(dStr, 1, 4) + 0
    m := SubStr(dStr, 5, 2) + 0
    d := SubStr(dStr, 7, 2) + 0
    return true
}

SSOK_CalcMakeDate(y, m, d)
{
    mm := SubStr("0" . m, -1)
    dd := SubStr("0" . d, -1)
    return y . mm . dd
}

SSOK_CalcParseSingleDate(str)
{
    s := Trim(str, " `t`r`n")
    if (s = "")
        return ""

    ; 0. 여러 줄이 들어온 경우(줄바꿈 등) 가장 마지막 유효 줄 선택
    if InStr(s, "`n")
    {
        lines := StrSplit(s, "`n", "`r `t")
        Loop, % lines.Length()
        {
            idx := lines.Length() - A_Index + 1
            cand := Trim(lines[idx], " `t`r`n")
            if (cand != "")
            {
                s := cand
                break
            }
        }
    }

    ; 1. 괄호 안의 요일이나 부가 정보 제거 (예: (화), (목), (수), (월요일) 등)
    s := RegExReplace(s, "\([^)]*\)", "")

    ; 2. 한글 요일 단독 표기 제거 (예: "2026.1.1. 수요일", "2026-09-09 화")
    s := RegExReplace(s, "(월|화|수|목|금|토|일)(요일)?", "")

    ; 3. 한글 년, 월, 일 구분자를 점(.)으로 치환
    s := RegExReplace(s, "[년월일]", ".")

    ; 4. 슬래시(/), 대시(-), 언더바(_), 공백( )을 점(.)으로 치환
    s := RegExReplace(s, "[/\-_ \t]+", ".")

    ; 5. 연속된 점(..)을 하나로 축소
    s := RegExReplace(s, "\.+", ".")

    ; 6. 앞뒤의 점(.), 등호(=), 특수문자 제거
    s := RegExReplace(s, "^[.=]+|[.=]+$", "")

    ; 형태 1: 8자리 연속 숫자 (예: 20140101)
    if RegExMatch(s, "^([0-9]{4})([0-9]{2})([0-9]{2})$", m)
    {
        y := m1 + 0, mo := m2 + 0, d := m3 + 0
        if SSOK_CalcIsValidDate(y, mo, d)
            return SSOK_CalcMakeDate(y, mo, d)
    }

    ; 형태 2: 점으로 구분된 년.월.일 (예: 2026.1.1, 2026.09.09, 2026-9.1.)
    if RegExMatch(s, "^([0-9]{4})\.([0-9]{1,2})\.([0-9]{1,2})$", m)
    {
        y := m1 + 0, mo := m2 + 0, d := m3 + 0
        if SSOK_CalcIsValidDate(y, mo, d)
            return SSOK_CalcMakeDate(y, mo, d)
    }

    ; 형태 3: 점으로 구분된 년.월 (일이 생략된 경우 1일로 간주. 예: 2029.09., 2026.1)
    if RegExMatch(s, "^([0-9]{4})\.([0-9]{1,2})$", m)
    {
        y := m1 + 0, mo := m2 + 0, d := 1
        if SSOK_CalcIsValidDate(y, mo, d)
            return SSOK_CalcMakeDate(y, mo, d)
    }

    return ""
}

SSOK_CalcDateDiffYMD(a, b)
{
    nextB := b
    EnvAdd, nextB, 1, Days
    
    y1 := SubStr(a, 1, 4) + 0
    m1 := SubStr(a, 5, 2) + 0
    d1 := SubStr(a, 7, 2) + 0
    
    ny := SubStr(nextB, 1, 4) + 0
    nm := SubStr(nextB, 5, 2) + 0
    nd := SubStr(nextB, 7, 2) + 0
    
    curY := ny
    curM := nm
    curD := nd
    
    if (curD < d1)
    {
        prevM := curM - 1
        prevY := curY
        if (prevM = 0)
        {
            prevM := 12
            prevY -= 1
        }
        if (prevM = 1 || prevM = 3 || prevM = 5 || prevM = 7 || prevM = 8 || prevM = 10 || prevM = 12)
            dim := 31
        else if (prevM = 4 || prevM = 6 || prevM = 9 || prevM = 11)
            dim := 30
        else
        {
            isLeap := (Mod(prevY, 4) = 0 && (Mod(prevY, 100) != 0 || Mod(prevY, 400) = 0))
            dim := isLeap ? 29 : 28
        }
        curD += dim
        curM -= 1
    }
    
    diffD := curD - d1
    
    if (curM < m1)
    {
        curM += 12
        curY -= 1
    }
    
    diffM := curM - m1
    diffY := curY - y1
    
    return diffY . "년 " . diffM . "월 " . diffD . "일"
}

SSOK_CalcDateRange(a, b, rate := 100)
{
    if (a > b)
        return "종료일이 시작일보다 앞섭니다."
    diff := b
    EnvSub, diff, %a%, Days
    total := diff + 1
    weekdays := 0
    holidays := 0
    cur := a
    Loop, %total%
    {
        FormatTime, wd, %cur%, WDay
        if (wd >= 2 && wd <= 6)
            weekdays++
        else
            holidays++
        EnvAdd, cur, 1, Days
    }
    FormatTime, oa, %a%, yyyy. M. d.(ddd)
    FormatTime, ob, %b%, yyyy. M. d.(ddd)

    ymdStr := SSOK_CalcDateDiffYMD(a, b)

    ; 사용자 지정 요청 형식:
    ; 2025. 1. 1.(수)~2026. 1. 1.(목), 366일
    ;
    ; - 1년 0월 1일
    ;
    ; - 평일: 262일  /  주말(토·일): 104일
    res := oa . "~" . ob . ", " . SSOK_CalcAddCommas(total) . "일`n`n"
    res .= "- " . ymdStr . "`n`n"
    res .= "- 평일: " . SSOK_CalcAddCommas(weekdays) . "일  /  주말(토·일): " . SSOK_CalcAddCommas(holidays) . "일"

    rateStr := SSOK_CalcApplyRate(ymdStr, rate)
    if (rateStr != "")
        res .= "`n`n" . rateStr

    return res
}

SSOK_CalcDate(in1, in2 := "", rate := 100)
{
    s1 := Trim(in1, " `t`r`n")
    s2 := Trim(in2, " `t`r`n")

    if (s2 != "")
    {
        ; in2가 숫자(일수 오프셋)인 경우: +100, -50, 100, 100일 등
        if RegExMatch(s2, "^([+-]?)\s*([0-9]+)\s*일?$", om)
        {
            d1 := SSOK_CalcParseSingleDate(s1)
            if (!d1)
                return "시작 날짜를 확인하세요: " . s1
            n := om2 + 0
            if (om1 = "-")
                n := -n
            base := d1
            EnvAdd, base, %n%, Days
            FormatTime, oa, %d1%, yyyy. M. d.(ddd)
            FormatTime, ob, %base%, yyyy. M. d.(ddd)
            signStr := (n >= 0) ? ("+" . n) : ("" . n)
            return oa . " " . signStr . "일 = " . ob
        }

        ; in2도 날짜인 경우: 기간 계산
        d1 := SSOK_CalcParseSingleDate(s1)
        d2 := SSOK_CalcParseSingleDate(s2)
        if (!d1)
            return "시작 날짜를 확인하세요: " . s1
        if (!d2)
            return "종료 날짜를 확인하세요: " . s2
        return SSOK_CalcDateRange(d1, d2, rate)
    }

    ; in1 안에 범위 구분자(~, -, to)가 있는 경우
    if InStr(s1, "~")
    {
        pos := InStr(s1, "~")
        p1 := SubStr(s1, 1, pos - 1)
        p2 := SubStr(s1, pos + 1)

d1 := SSOK_CalcParseSingleDate(p1)
        d2 := SSOK_CalcParseSingleDate(p2)
        if (d1 && d2)
            return SSOK_CalcDateRange(d1, d2, rate)
    }
    else if InStr(s1, " - ")
    {
        pos := InStr(s1, " - ")
        p1 := SubStr(s1, 1, pos - 1)
        p2 := SubStr(s1, pos + 3)
        d1 := SSOK_CalcParseSingleDate(p1)
        d2 := SSOK_CalcParseSingleDate(p2)
        if (d1 && d2)
            return SSOK_CalcDateRange(d1, d2, rate)
    }

    ; in1 안에 오프셋이 있는 경우 (예: 2014.1.1 + 100일)
    if RegExMatch(s1, "^(.+?)\s*([+-])\s*([0-9]+)\s*일?$", om)
    {
        d1 := SSOK_CalcParseSingleDate(om1)
        if (d1)
        {
            n := om3 + 0
            if (om2 = "-")
                n := -n
            base := d1
            EnvAdd, base, %n%, Days
            FormatTime, oa, %d1%, yyyy. M. d.(ddd)
            FormatTime, ob, %base%, yyyy. M. d.(ddd)
            signStr := (n >= 0) ? ("+" . n) : ("" . n)
            return oa . " " . signStr . "일 = " . ob
        }
    }

    ; 단일 날짜
    d1 := SSOK_CalcParseSingleDate(s1)
    if (d1)
    {
        FormatTime, oa, %d1%, yyyy. M. d.(ddd)
        return oa
    }

    return "날짜 예: 2014.1.1 / 2014-1-1 / 2014. 1. 1.~2025. 1. 1."
}

SSOK_CalcAge(input)
{
    input := Trim(input, " `t`r`n")
    dates := []

    ; 쉼표(,), 물결표(~), 줄바꿈, " - " 등을 구분자로 분리 시도
    splitStr := RegExReplace(input, "\s+-\s+", ",")
    splitStr := RegExReplace(splitStr, "[\r\n~]+", ",")
    if InStr(splitStr, ",")
    {
        Loop, Parse, splitStr, `,
        {
            field := Trim(A_LoopField, " `t`r`n")
            if (field != "")
            {
                d := SSOK_CalcParseSingleDate(field)
                if (d)
                    dates.Push(d)
            }
        }
    }
    else
    {
        d := SSOK_CalcParseSingleDate(input)
        if (d)
            dates.Push(d)
    }

    ; 만약 구분자 분리로 2개 날짜가 안 잡힌 경우(예: 공백으로 두 날짜가 입력된 경우 등)
    if (dates.Length() < 2)
    {
        tempDates := []
        pos := 1
        while RegExMatch(input, "O)(\d{4})[년./\- \t]+(\d{1,2})[월./\- \t]+(\d{1,2})일?\.?", m, pos)
        {
            y := m[1] + 0, mo := m[2] + 0, d := m[3] + 0
            if SSOK_CalcIsValidDate(y, mo, d)
                tempDates.Push(SSOK_CalcMakeDate(y, mo, d))
            if (!m || m.Len(0) <= 0)
                break
            pos := m.Pos(0) + m.Len(0)
        }
        if (tempDates.Length() >= dates.Length())
            dates := tempDates
    }

    if (dates.Length() = 0)
    {
        pos := 1
        while RegExMatch(input, "O)(\d{4})(\d{2})(\d{2})", m, pos)
        {
            y := m[1] + 0, mo := m[2] + 0, d := m[3] + 0
            if SSOK_CalcIsValidDate(y, mo, d)
                dates.Push(SSOK_CalcMakeDate(y, mo, d))
            if (!m || m.Len(0) <= 0)
                break
            pos := m.Pos(0) + m.Len(0)
        }
    }
    if (dates.Length() < 1)
        return "생년월일을 입력하세요. (예: 1990-05-15 또는 1990-05-15, 2024-03-01)"
    birthDate := dates[1]
    isCustomBase := (dates.Length() >= 2)
    if (isCustomBase)
        baseDate := dates[2]
    else
    {
        FormatTime, today,, yyyyMMdd
        baseDate := today
    }
    by := SubStr(birthDate, 1, 4) + 0
    bm := SubStr(birthDate, 5, 2) + 0
    bd := SubStr(birthDate, 7, 2) + 0
    ty := SubStr(baseDate, 1, 4) + 0
    tm := SubStr(baseDate, 5, 2) + 0
    td := SubStr(baseDate, 7, 2) + 0
    if (birthDate > baseDate)
        return "생년월일이 기준일자보다 미래일 수 없습니다."
    manAge := ty - by
    isBirthdayPassed := false
    if (tm > bm || (tm = bm && td >= bd))
        isBirthdayPassed := true
    else
        manAge--
    yeonAge := ty - by
    diffDays := baseDate
    EnvSub, diffDays, %birthDate%, Days
    FormatTime, bFmt, %birthDate%, yyyy. M. d.(ddd)
    FormatTime, tFmt, %baseDate%, yyyy. M. d.(ddd)
    res := "[만 나이] " . manAge . "세 /  [연 나이] " . yeonAge . "세`n`n"
    res .= "- " . bFmt . "~" . tFmt . "`n"
    res .= "- 출생 후 " . SSOK_CalcAddCommas(diffDays + 1) . "일째"

    ; 정년퇴직일 계산 (만 60세, 만 65세)
    ; 1) 공무원: 1~6월 생일 -> 6월 30일, 7~12월 생일 -> 12월 31일
    g60y := by + 60
    g60d := (bm >= 1 && bm <= 6) ? (g60y . ". 6. 30.") : (g60y . ". 12. 31.")
    g65y := by + 65
    g65d := (bm >= 1 && bm <= 6) ? (g65y . ". 6. 30.") : (g65y . ". 12. 31.")

    ; 2) 공무직: 3~8월 생일 -> 8월 31일, 9~12월 생일 -> 익년 2월 말일, 1~2월 생일 -> 당해 2월 말일
    w60y := by + 60
    if (bm >= 3 && bm <= 8)
        w60d := w60y . ". 8. 31."
    else if (bm >= 9 && bm <= 12)
    {
        ny := w60y + 1
        febEnd := ((Mod(ny, 4) = 0 && Mod(ny, 100) != 0) || Mod(ny, 400) = 0) ? 29 : 28
        w60d := ny . ". 2. " . febEnd . "."
    }
    else
    {
        febEnd := ((Mod(w60y, 4) = 0 && Mod(w60y, 100) != 0) || Mod(w60y, 400) = 0) ? 29 : 28
        w60d := w60y . ". 2. " . febEnd . "."
    }

    w65y := by + 65
    if (bm >= 3 && bm <= 8)
        w65d := w65y . ". 8. 31."
    else if (bm >= 9 && bm <= 12)
    {
        ny := w65y + 1
        febEnd := ((Mod(ny, 4) = 0 && Mod(ny, 100) != 0) || Mod(ny, 400) = 0) ? 29 : 28
        w65d := ny . ". 2. " . febEnd . "."
    }
    else
    {
        febEnd := ((Mod(w65y, 4) = 0 && Mod(w65y, 100) != 0) || Mod(w65y, 400) = 0) ? 29 : 28
        w65d := w65y . ". 2. " . febEnd . "."
    }

    res .= "`n`n[정년퇴직일]`n"
    res .= "● 공무원: 만60세 " . g60d . "  |  만65세 " . g65d . "`n"
    res .= "● 공무직: 만60세 " . w60d . "  |  만65세 " . w65d
    return res
}

SSOK_CalcBid(input)
{
    input := Trim(input)
    period := 5
    bidPart := input
    if InStr(input, ",")
    {
        StringSplit, bp, input, `,
        bidPart := bp1
        if RegExMatch(bp2, "(\d+)", pm)
            period := pm1 + 0
    }
    else if RegExMatch(input, "(\d+)\s*일", pm)
    {
        period := pm1 + 0
    }

    bidDate := SSOK_CalcParseSingleDate(bidPart)
    if (!bidDate)
    {
        if RegExMatch(input, "O)(\d{4})[./-](\d{1,2})[./-](\d{1,2})", bm)
            bidDate := SSOK_CalcMakeDate(bm[1]+0, bm[2]+0, bm[3]+0)
    }
    if (!bidDate)
        return "공고 날짜 형식을 확인하세요. (예: 2026-09-08, 5일)"

    if (period <= 0)
        return "공고 기간은 1일 이상이어야 합니다."

    if (period <= 3)
    {
        ; 공고기간 3일 (3일 이하): 공휴일 제외해서 순수 평일만 카운트
        ruleText := "3일: 공고일·마감일 제외, 순수 평일"
        cur := bidDate
        EnvAdd, cur, 1, Days
        counted := 0
        Loop
        {
            d8 := SubStr(cur, 1, 8)
            if (!SSOK_Tool_IsKoreaNonWorkday(d8))
                counted++
            if (counted = period)
                break
            EnvAdd, cur, 1, Days
        }
        expireDate := cur
    }
    else
    {
        ; 5일, 7일 등 이상: 공휴일 포함 카운트
        ruleText := period . "일: 공고일·마감일 제외, 공휴일 포함"
        expireDate := bidDate
        EnvAdd, expireDate, %period%, Days
    }

    ; 공고기간에는 공고일과 입찰서 제출마감일(개찰일)이 포함되지 않으므로, 만료 익일부터 마감 가능
    closeDate := expireDate
    EnvAdd, closeDate, 1, Days
    isDelayed := false
    Loop
    {
        d8 := SubStr(closeDate, 1, 8)
        if (!SSOK_Tool_IsKoreaNonWorkday(d8))
            break
        isDelayed := true
        EnvAdd, closeDate, 1, Days
    }
    FormatTime, bidFmt, %bidDate%, yyyy. M. d.(ddd)
    FormatTime, clsFmt, %closeDate%, yyyy. M. d.(ddd)

    res := "- 입찰공고일: " . bidFmt . "`n"
    res .= "- 법정공고기간: " . period . "일 (" . ruleText . ")`n"
    res .= "- 입찰서 제출 마감일:  " . clsFmt
    if (isDelayed)
        res .= "`n`n* 마감일이 토·일·공휴일에 해당하여 익일 평일로 순연됨"
    return res
}

SSOK_CalcWorkdays(input)
{
    input := Trim(input)
    if InStr(input, "~")
        StringSplit, p, input, ~
    else if InStr(input, " - ")
        StringSplit, p, input, -
    else if InStr(input, ",")
        StringSplit, p, input, `,
    else
        StringSplit, p, input, ~
    d1 := SSOK_CalcParseSingleDate(p1)
    d2 := SSOK_CalcParseSingleDate(p2)
    if (!d1 || !d2)
        return "날짜 형식을 확인하세요. (예: 2026-09-08 ~ 2026-09-30)"
    a := d1
    b := d2
    if (a > b)
        return "시작일이 종료일보다 늦습니다."
    diff := b
    EnvSub, diff, %a%, Days
    totalDays := diff + 1
    workdays := 0
    holidays := 0
    cur := a
    Loop, %totalDays%
    {
        d8 := SubStr(cur, 1, 8)
        if (SSOK_Tool_IsKoreaNonWorkday(d8))
            holidays++
        else
            workdays++
        EnvAdd, cur, 1, Days
    }
    FormatTime, oa, %a%, yyyy. M. d.(ddd)
    FormatTime, ob, %b%, yyyy. M. d.(ddd)
    return "[근무일 계산] 총 " . SSOK_CalcAddCommas(totalDays) . "일`n- 실제 근무일: " . SSOK_CalcAddCommas(workdays) . "일  /  휴일(주말·공휴일): " . SSOK_CalcAddCommas(holidays) . "일`n- 기간: " . oa . " ~ " . ob
}
SSOK_CalcWorkHours(in1, in2 := "")
{
    s1 := Trim(in1)
    s2 := Trim(in2)
    p1 := s1
    p2 := s2
    if (p2 = "")
    {
        if InStr(p1, "~")
            StringSplit, sp, p1, ~
        else if InStr(p1, " - ")
            StringSplit, sp, p1, -
        else if InStr(p1, ",")
            StringSplit, sp, p1, `,
        p1 := sp1
        p2 := sp2
    }
    p1 := Trim(p1)
    p2 := Trim(p2)
    if (p1 = "" || p2 = "")
        return "시작시간과 종료시간을 입력하세요. (예: 2026-09-08 08:30 ~ 17:30)"

    pr1 := SSOK_CalcParseDateTimeParts(p1)
    pr2 := SSOK_CalcParseDateTimeParts(p2)
    if (!pr1 || !pr2)
        return "시간 형식을 확인하세요. (예: 08:30 또는 2026-09-08 08:30)"

    FormatTime, today8,, yyyyMMdd
    d1 := (pr1.d != "") ? pr1.d : today8
    d2 := (pr2.d != "") ? pr2.d : ""

    if (d2 = "")
    {
        d2 := d1
        mins1 := pr1.h * 60 + pr1.m
        mins2 := pr2.h * 60 + pr2.m
        if (mins2 < mins1)
            EnvAdd, d2, 1, Days
    }

    ts1 := d1 . SubStr("0" . pr1.h, -1) . SubStr("0" . pr1.m, -1) . "00"
    ts2 := d2 . SubStr("0" . pr2.h, -1) . SubStr("0" . pr2.m, -1) . "00"

    diffMins := ts2
    EnvSub, diffMins, %ts1%, Minutes
    if (diffMins < 0)
        diffMins := 0

    days := diffMins // 1440
    rem := Mod(diffMins, 1440)
    hours := rem // 60
    mins := Mod(rem, 60)

    FormatTime, dt1Fmt, %ts1%, yyyy. M. d.(ddd) HH:mm
    FormatTime, dt2Fmt, %ts2%, yyyy. M. d.(ddd) HH:mm
    res := dt1Fmt . " ~ " . dt2Fmt . "`n`n"
    res .= "총 근무시간 " . SSOK_CalcAddCommas(diffMins) . "분`n"
    if (days > 0)
        res .= days . "일 " . hours . "시간 " . mins . "분`n`n"
    else
        res .= hours . "시간 " . mins . "분`n`n"
    res .= "10진수 변환: " . Format("{:0.4f}", diffMins / 60)
    return res

}

SSOK_CalcDiffMinutes(s1, s2)
{
    p1 := SSOK_CalcParseDateTimeParts(s1)
    p2 := SSOK_CalcParseDateTimeParts(s2)
    if (!p1 || !p2)
        return "__ERROR__"

    d1 := p1.d, h1 := p1.h, m1 := p1.m
    d2 := p2.d, h2 := p2.h, m2 := p2.m

    if (d1 != "" && d2 != "")
    {
        ts1 := d1 . SubStr("0" . h1, -1) . SubStr("0" . m1, -1) . "00"
        ts2 := d2 . SubStr("0" . h2, -1) . SubStr("0" . m2, -1) . "00"
        diff := ts2
        EnvSub, diff, %ts1%, Minutes
        return (diff < 0) ? 0 : diff
    }
    else
    {
        mins1 := h1 * 60 + m1
        mins2 := h2 * 60 + m2
        if (mins2 < mins1)
            totalMins := (mins2 + 1440) - mins1
        else
            totalMins := mins2 - mins1
        return totalMins
    }
}

SSOK_CalcParseDateTimeParts(s)
{
    s := Trim(s)
    datePart := ""
    if RegExMatch(s, "(\d{4}[./-]\d{1,2}[./-]\d{1,2})", dm)
    {
        datePart := SSOK_CalcParseSingleDate(dm1)
        s := StrReplace(s, dm1, "")
    }

    hh := -1
    mi := -1

    if RegExMatch(s, "(\d{1,2})\s*:\s*(\d{2})", tm)
    {
        hh := tm1 + 0
        mi := tm2 + 0
    }
    else if RegExMatch(s, "(\d{1,2})\s*시\s*(\d{1,2})?\s*분?", tm)
    {
        hh := tm1 + 0
        mi := (tm2 != "") ? (tm2 + 0) : 0
    }
    else if RegExMatch(Trim(s), "^(\d{2})(\d{2})$", tm)
    {
        hh := tm1 + 0
        mi := tm2 + 0
    }
    else if RegExMatch(Trim(s), "^(\d{1,2})$", tm)
    {
        hh := tm1 + 0
        mi := 0
    }

    if (hh < 0 || hh > 23 || mi < 0 || mi > 59)
        return false

    return {d: datePart, h: hh, m: mi}
}




SSOK_CalcVat(input)
{
    s := input
    isAdd := InStr(s, "+")
    numStr := RegExReplace(s, "[^0-9]", "")
    if (numStr = "")
        return "금액을 입력하세요. (예: 10,000)"
    amt := Round(numStr + 0)

    supply1 := amt
    vat1 := Round(supply1 * 0.1)
    total1 := supply1 + vat1

    total2 := amt
    supply2 := Round(total2 / 1.1)
    vat2 := total2 - supply2

    if (isAdd)
    {
        return "■ 공급가액 + 부가세(10%) 가산 시`n - 공급가액: " . SSOK_CalcAddCommas(supply1) . "원`n - 부가세(10%): " . SSOK_CalcAddCommas(vat1) . "원`n - 합계금액: " . SSOK_CalcAddCommas(total1) . "원"
    }
    else
    {
        res := "■ 공급가액 + 부가세 10% 가산 시`n"
        res .= " - 공급가액: " . SSOK_CalcAddCommas(supply1) . "원`n"
        res .= " - 부가세(10%): " . SSOK_CalcAddCommas(vat1) . "원`n"
        res .= " - 합계금액(VAT포함): " . SSOK_CalcAddCommas(total1) . "원`n`n"
        res .= "■ 합계금액(VAT포함)에서 공급가액·부가세 분리 시`n"
        res .= " - 공급가액: " . SSOK_CalcAddCommas(supply2) . "원`n"
        res .= " - 부가세(10%): " . SSOK_CalcAddCommas(vat2) . "원`n"
        res .= " - 합계금액: " . SSOK_CalcAddCommas(total2) . "원"
        return res
    }
}

SSOK_CalcGetBudgetBreakdown(cat, inputStr, ByRef formulaOut)
{
    numStr := RegExReplace(inputStr, "[^0-9]", "")
    totalAmt := Round(numStr + 0)
    if (totalAmt <= 0)
        totalAmt := 1000000
    else if (totalAmt < 1000)
        totalAmt := totalAmt * 1000
    else
        totalAmt := Round(totalAmt / 1000) * 1000

    formulaOut := ""

    ; 1. 교육운영비 (운영물품 구매) - 단가 20,000원/10,000원 등
    if (InStr(cat, "교육운영비") || InStr(cat, "운영물품") || InStr(cat, "물품"))
    {
        if (Mod(totalAmt, 2) = 0)
        {
            half := totalAmt // 2
            unitPrice := 0
            cnt := 0

            units := [50000, 30000, 25000, 20000, 15000, 10000, 5000, 2000, 1000]
            for idx, u in units
            {
                if (half >= u * 2 && Mod(half, u) = 0)
                {
                    unitPrice := u
                    cnt := half // u
                    break
                }
            }

            if (unitPrice > 0)
            {
                formulaOut := SSOK_CalcAddCommas(unitPrice) . " * " . cnt . " * 2"
                return "- 교육활동 운영물품 및 재료 구입: " . SSOK_CalcAddCommas(unitPrice) . "원 × " . cnt . "명 × 2회 = " . SSOK_CalcAddCommas(totalAmt) . "원"
            }
            else
            {
                formulaOut := SSOK_CalcAddCommas(half) . " * 2"
                return "- 교육활동 운영물품 구입: " . SSOK_CalcAddCommas(half) . "원 × 2종 = " . SSOK_CalcAddCommas(totalAmt) . "원"
            }
        }
        else
        {
            formulaOut := SSOK_CalcAddCommas(totalAmt) . " * 1"
            return "- 교육활동 운영물품 구입: " . SSOK_CalcAddCommas(totalAmt) . "원 × 1종 = " . SSOK_CalcAddCommas(totalAmt) . "원"
        }
    }
    ; 2. 운영수당 (강사수당)
    else if (InStr(cat, "운영수당") || InStr(cat, "강사"))
    {
        if (Mod(totalAmt, 200000) = 0 && (totalAmt // 200000) >= 2)
        {
            cnt := totalAmt // 200000
            formulaOut := "100,000 * 2 * " . cnt
            return "- 외부 전문강사 수당: 100,000원 × 2시간 × " . cnt . "회 = " . SSOK_CalcAddCommas(totalAmt) . "원"
        }
        else if (Mod(totalAmt, 100000) = 0)
        {
            cnt := totalAmt // 100000
            if (cnt >= 2)
            {
                formulaOut := "50,000 * 2 * " . cnt
                return "- 외부 강사 지도수당: 50,000원 × 2시간 × " . cnt . "회 = " . SSOK_CalcAddCommas(totalAmt) . "원"
            }
            else
            {
                formulaOut := "50,000 * 1 * 2"
                return "- 일반강사 수당: 50,000원 × 1시간 × 2회 = 100,000원"
            }
        }
        else if (Mod(totalAmt, 50000) = 0)
        {
            cnt := totalAmt // 50000
            if (cnt >= 2)
            {
                formulaOut := "50,000 * 1 * " . cnt
                return "- 일반강사 수당: 50,000원 × 1시간 × " . cnt . "회 = " . SSOK_CalcAddCommas(totalAmt) . "원"
            }
            else
            {
                formulaOut := "25,000 * 1 * 2"
                return "- 보조강사 지도수당: 25,000원 × 1시간 × 2회 = 50,000원"
            }
        }
        else if (Mod(totalAmt, 2) = 0)
        {
            half := totalAmt // 2
            formulaOut := SSOK_CalcAddCommas(half) . " * 2"
            return "- 강사 지도수당: " . SSOK_CalcAddCommas(half) . "원 × 2회 = " . SSOK_CalcAddCommas(totalAmt) . "원"
        }
        else
        {
            formulaOut := SSOK_CalcAddCommas(totalAmt) . " * 1"
            return "- 강사 지도수당: " . SSOK_CalcAddCommas(totalAmt) . "원 × 1회 = " . SSOK_CalcAddCommas(totalAmt) . "원"
        }
    }
    ; 3. 일반수용비 (단가 약 1만원 기준, 끝자리 1,000원 이상)
    else if (InStr(cat, "일반수용비") || InStr(cat, "수용비"))
    {
        if (Mod(totalAmt, 10000) = 0 && (totalAmt // 10000) >= 2)
        {
            cnt := totalAmt // 10000
            formulaOut := "10,000 * " . cnt
            return "- 사무·운영 소모품 구입: 10,000원 × " . cnt . "개 = " . SSOK_CalcAddCommas(totalAmt) . "원"
        }
        else if (Mod(totalAmt, 10000) = 0)
        {
            formulaOut := "5,000 * 2"
            return "- 사무·운영 소모품 구입: 5,000원 × 2개 = 10,000원"
        }

        ; 1만원 근처의 1,000원 단위 단가 탐색
        divs := [15000, 12000, 8000, 6000, 5000, 4000, 3000, 2000, 1000]
        for idx, d in divs
        {
            if (Mod(totalAmt, d) = 0 && (totalAmt // d) >= 2)
            {
                cnt := totalAmt // d
                formulaOut := SSOK_CalcAddCommas(d) . " * " . cnt
                return "- 사무·운영 소모품 구입: " . SSOK_CalcAddCommas(d) . "원 × " . cnt . "개 = " . SSOK_CalcAddCommas(totalAmt) . "원"
            }
        }

        if (Mod(totalAmt, 2) = 0)
        {
            half := totalAmt // 2
            formulaOut := SSOK_CalcAddCommas(half) . " * 2"
            return "- 사무·운영 소모품 구입: " . SSOK_CalcAddCommas(half) . "원 × 2종 = " . SSOK_CalcAddCommas(totalAmt) . "원"
        }
        else
        {
            formulaOut := SSOK_CalcAddCommas(totalAmt) . " * 1"
            return "- 사무·운영 소모품 구입: " . SSOK_CalcAddCommas(totalAmt) . "원 × 1개 = " . SSOK_CalcAddCommas(totalAmt) . "원"
        }
    }
    ; 4. 업무추진비 (단가 약 3만원 기준, 소수점 없는 정수, 1줄 산출)
    else if (InStr(cat, "업무추진비"))
    {
        if (Mod(totalAmt, 60000) = 0 && (totalAmt // 60000) >= 1)
        {
            persons := totalAmt // 60000
            if (persons >= 2)
            {
                formulaOut := "30,000 * " . persons . " * 2"
                return "- 협의회 식비: 30,000원 × " . persons . "명 × 2회 = " . SSOK_CalcAddCommas(totalAmt) . "원"
            }
            else
            {
                formulaOut := "30,000 * 2"
                return "- 협의회 식비: 30,000원 × 2명 = 60,000원"
            }
        }
        else if (Mod(totalAmt, 30000) = 0)
        {
            persons := totalAmt // 30000
            formulaOut := "30,000 * " . persons
            return "- 협의회 식비: 30,000원 × " . persons . "명 = " . SSOK_CalcAddCommas(totalAmt) . "원"
        }
        else if (Mod(totalAmt, 25000) = 0 && (totalAmt // 25000) >= 2)
        {
            persons := totalAmt // 25000
            if (Mod(persons, 2) = 0)
            {
                p := persons // 2
                formulaOut := "25,000 * " . p . " * 2"
                return "- 협의회 식비: 25,000원 × " . p . "명 × 2회 = " . SSOK_CalcAddCommas(totalAmt) . "원"
            }
            else
            {
                formulaOut := "25,000 * " . persons
                return "- 협의회 식비: 25,000원 × " . persons . "명 = " . SSOK_CalcAddCommas(totalAmt) . "원"
            }
        }
        else if (Mod(totalAmt, 20000) = 0 && (totalAmt // 20000) >= 2)
        {
            persons := totalAmt // 20000
            if (Mod(persons, 2) = 0)
            {
                p := persons // 2
                formulaOut := "20,000 * " . p . " * 2"
                return "- 협의회 식비: 20,000원 × " . p . "명 × 2회 = " . SSOK_CalcAddCommas(totalAmt) . "원"
            }
            else
            {
                formulaOut := "20,000 * " . persons
                return "- 협의회 식비: 20,000원 × " . persons . "명 = " . SSOK_CalcAddCommas(totalAmt) . "원"
            }
        }

        ; 3만원 미만 또는 3만원 배수가 아닌 경우: 회의 다과·음료비
        snackDivs := [5000, 4000, 3000, 2000, 1000]
        for idx, d in snackDivs
        {
            if (Mod(totalAmt, d) = 0 && (totalAmt // d) >= 2)
            {
                cnt := totalAmt // d
                formulaOut := SSOK_CalcAddCommas(d) . " * " . cnt
                return "- 회의 다과·음료비: " . SSOK_CalcAddCommas(d) . "원 × " . cnt . "명 = " . SSOK_CalcAddCommas(totalAmt) . "원"
            }
        }

        if (Mod(totalAmt, 2) = 0)
        {
            half := totalAmt // 2
            formulaOut := SSOK_CalcAddCommas(half) . " * 2"
            return "- 회의 다과·음료비: " . SSOK_CalcAddCommas(half) . "원 × 2회 = " . SSOK_CalcAddCommas(totalAmt) . "원"
        }
        else
        {
            formulaOut := SSOK_CalcAddCommas(totalAmt) . " * 1"
            return "- 회의 다과·음료비: " . SSOK_CalcAddCommas(totalAmt) . "원 × 1회 = " . SSOK_CalcAddCommas(totalAmt) . "원"
        }
    }
    ; 5. 비품비 (단가 약 50만원 기준, 대/종/개, 1,000원 단위, 1줄 산출)
    else if (InStr(cat, "비품비"))
    {
        if (totalAmt >= 1000000 && Mod(totalAmt, 500000) = 0)
        {
            cnt := totalAmt // 500000
            formulaOut := "500,000 * " . cnt
            return "- 교육용 비품 구입: 500,000원 × " . cnt . "대 = " . SSOK_CalcAddCommas(totalAmt) . "원"
        }

        divs := [500000, 300000, 250000, 200000, 150000, 100000, 80000, 75000, 60000, 50000, 40000, 30000, 25000, 20000, 15000, 10000, 8000, 6000, 5000, 4000, 3000, 2000, 1000]
        for idx, d in divs
        {
            if (Mod(totalAmt, d) = 0 && (totalAmt // d) >= 2)
            {
                cnt := totalAmt // d
                unitName := (d >= 200000) ? "대" : (d >= 50000) ? "종" : "개"
                formulaOut := SSOK_CalcAddCommas(d) . " * " . cnt
                return "- 교육용 비품 구입: " . SSOK_CalcAddCommas(d) . "원 × " . cnt . unitName . " = " . SSOK_CalcAddCommas(totalAmt) . "원"
            }
        }

        if (Mod(totalAmt, 2) = 0)
        {
            half := totalAmt // 2
            unitName := (half >= 200000) ? "대" : (half >= 50000) ? "종" : "개"
            formulaOut := SSOK_CalcAddCommas(half) . " * 2"
            return "- 교육용 비품 구입: " . SSOK_CalcAddCommas(half) . "원 × 2" . unitName . " = " . SSOK_CalcAddCommas(totalAmt) . "원"
        }
        else
        {
            formulaOut := SSOK_CalcAddCommas(totalAmt) . " * 1"
            return "- 교육용 비품 구입: " . SSOK_CalcAddCommas(totalAmt) . "원 × 1개 = " . SSOK_CalcAddCommas(totalAmt) . "원"
        }
    }

    return ""
}

SSOK_Tool_SidebarDeleteProxy:
    SSOK_ToolDynamicLabel := "SSOK_Sidebar_Delete"
    if IsLabel(SSOK_ToolDynamicLabel)
        Gosub, %SSOK_ToolDynamicLabel%
return
SSOK_Sidebar_WorkTools:
    Gosub, SSOK_ShowWorkToolsGui
return

SSOK_ShowWorkToolsGui:
    ; 업무용 도구 가로폭은 현재 메인 메뉴(사이드바)보다 20px 넓게 사용
    SSOK_WorkToolsW := SSOK_SidebarW + 20
    if (SSOK_WorkToolsW = "" || SSOK_WorkToolsW < 132)
        SSOK_WorkToolsW := 132

    SSOK_WorkToolsButtonW := SSOK_WorkToolsW - 16
    SSOK_WorkToolsSettingsW := 30
    SSOK_WorkToolsGap := 4
    SSOK_WorkToolsCalendarW := SSOK_WorkToolsButtonW - SSOK_WorkToolsSettingsW - SSOK_WorkToolsGap
    SSOK_WorkToolsSettingsX := 8 + SSOK_WorkToolsCalendarW + SSOK_WorkToolsGap

    ; 숫자 기능 2개는 같은 줄에 반씩 배치
    SSOK_WorkToolsNumGap := 4
    SSOK_WorkToolsNumW := Floor((SSOK_WorkToolsButtonW - SSOK_WorkToolsNumGap) / 2)
    SSOK_WorkToolsNumX2 := 8 + SSOK_WorkToolsNumW + SSOK_WorkToolsNumGap

    Gui, SSOKWorkTools:Destroy
    Gui, SSOKWorkTools:+AlwaysOnTop +ToolWindow +HwndSSOK_WorkToolsHwnd
    Gui, SSOKWorkTools:Color, F7FBFF
    ; 기존 s5.6에서 20% 확대 = s6.72
    Gui, SSOKWorkTools:Font, s6.72 bold, Malgun Gothic
    Gui, SSOKWorkTools:Add, Button, x8 y8 w%SSOK_WorkToolsCalendarW% h25 vSSOK_WorkTools_AdminCalendar gSSOK_WorkTools_AdminCalendarOpen, 행정업무달력
    Gui, SSOKWorkTools:Add, Button, x%SSOK_WorkToolsSettingsX% y8 w%SSOK_WorkToolsSettingsW% h25 gSSOK_WorkTools_AdminCalendarSettings, 설정
    Gui, SSOKWorkTools:Add, Button, x8 y39 w%SSOK_WorkToolsButtonW% h25 gSSOK_EDU_OpenOrgPicker, 학교 정보검색
    Gui, SSOKWorkTools:Add, Button, x8 y70 w%SSOK_WorkToolsButtonW% h25 gSSOK_WorkTools_CompanyInfo, 국세청·조달청 업체조회
    Gui, SSOKWorkTools:Add, Button, x8 y101 w%SSOK_WorkToolsButtonW% h25 gSSOK_WorkTools_Travel, 여비정산서
    Gui, SSOKWorkTools:Add, Button, x8 y132 w%SSOK_WorkToolsButtonW% h25 gSSOK_WorkTools_Calc, 계산기
    Gui, SSOKWorkTools:Add, Button, x8 y163 w%SSOK_WorkToolsButtonW% h25 gSSOK_WorkTools_AutoClick, 마우스 매크로
    Gui, SSOKWorkTools:Add, Button, x8 y194 w%SSOK_WorkToolsButtonW% h25 gSSOK_WorkTools_Timer, 업무용 타이머
    Gui, SSOKWorkTools:Add, Button, x8 y225 w%SSOK_WorkToolsButtonW% h25 gSSOK_WorkTools_Privacy, 개인정보 숨기기
    Gui, SSOKWorkTools:Add, Button, x8 y256 w%SSOK_WorkToolsNumW% h25 gSSOK_WorkTools_CommaToggle, 숫자-천원
    Gui, SSOKWorkTools:Add, Button, x%SSOK_WorkToolsNumX2% y256 w%SSOK_WorkToolsNumW% h25 gSSOK_WorkTools_MoneyToggle, 숫자-금액
    Gui, SSOKWorkTools:Add, Button, x8 y287 w%SSOK_WorkToolsButtonW% h25 gSSOK_WorkTools_BudgetDashboard, 예산 DashBoard
    Gui, SSOKWorkTools:Add, Button, x8 y318 w%SSOK_WorkToolsButtonW% h25 gSSOK_WorkTools_CardCompare, 법인카드내역비교
    Gui, SSOKWorkTools:Add, Button, x8 y349 w%SSOK_WorkToolsButtonW% h25 gSSOK_WorkTools_WorkPublic, 업무추진비공개
    Gui, SSOKWorkTools:Add, Button, x8 y380 w%SSOK_WorkToolsButtonW% h25 gSSOK_WorkTools_SchoolSearch, 학교검색 (전국)
    Gui, SSOKWorkTools:Add, Button, x8 y411 w%SSOK_WorkToolsButtonW% h25 gSSOK_WorkTools_SchoolSearchNational, 학교검색 (세종)
    Gui, SSOKWorkTools:Add, Button, x8 y442 w%SSOK_WorkToolsButtonW% h25 gSSOK_WorkTools_LocalFinanceInfo, 지방교육재정정보
    Gui, SSOKWorkTools:Add, Button, x8 y473 w%SSOK_WorkToolsButtonW% h25 gSSOK_WorkTools_ContractG2B, 계약현황 (나라장터)
    Gui, SSOKWorkTools:Add, Button, x8 y504 w%SSOK_WorkToolsButtonW% h25 gSSOK_WorkTools_ContractLofin365, 계약현황 (지방재정365)
    Gui, SSOKWorkTools:Add, Button, x8 y535 w%SSOK_WorkToolsButtonW% h25 gSSOK_WorkTools_ContractSejong, 계약현황 (세종)
    Gui, SSOKWorkTools:Add, Button, x8 y566 w%SSOK_WorkToolsButtonW% h25 gSSOK_OpenSettingsMenu, Setup && Update
    Gui, SSOKWorkTools:Add, Button, x8 y597 w%SSOK_WorkToolsButtonW% h25 vSSOK_WorkTools_Exit gSSOK_Tool_SidebarDeleteProxy, 종료
    Gui, SSOKWorkTools:Add, Button, x8 y628 w%SSOK_WorkToolsButtonW% h25 vSSOK_WorkTools_Win1 gSSOK_Advanced_Win1 Hidden, 간편 원인행위(win+2)
    Gui, SSOKWorkTools:Add, Button, x8 y659 w%SSOK_WorkToolsButtonW% h25 vSSOK_WorkTools_Win2 gSSOK_Advanced_Win2 Hidden, 간편 원인행위(win+4)
    Gui, SSOKWorkTools:Add, Button, x8 y690 w%SSOK_WorkToolsButtonW% h25 vSSOK_WorkTools_ExpenseDraft gSSOK_Advanced_ExpenseDraft Hidden, 간편 지출품의(win+1)

    SSOK_WorkToolsH := 629
    SSOK_WorkToolsBetaExpanded := 0

    SSOK_WorkToolsX := SSOK_SidebarX - SSOK_WorkToolsW
    SSOK_WorkToolsY := SSOK_SidebarY + SSOK_SidebarH - SSOK_WorkToolsH
    if (SSOK_WorkToolsX < SSOK_WorkAreaLeft)
        SSOK_WorkToolsX := SSOK_WorkAreaLeft
    if (SSOK_WorkToolsY < SSOK_WorkAreaTop)
        SSOK_WorkToolsY := SSOK_WorkAreaTop
    if (SSOK_WorkToolsY > SSOK_WorkAreaBottom - SSOK_WorkToolsH)
        SSOK_WorkToolsY := SSOK_WorkAreaBottom - SSOK_WorkToolsH

    Gui, SSOKWorkTools:Show, x%SSOK_WorkToolsX% y%SSOK_WorkToolsY% w%SSOK_WorkToolsW% h%SSOK_WorkToolsH%, 업무용 도구
    WinSet, AlwaysOnTop, On, ahk_id %SSOK_WorkToolsHwnd%
    WinActivate, ahk_id %SSOK_WorkToolsHwnd%
return

SSOK_WorkTools_AdminCalendarOpen:
    ; 업무용 도구에서는 ON/OFF 토글 없이 즉시 오늘의 행정업무달력 팝업을 엽니다.
    SSOK_AdminCalendar_ShowTodayPopup(true)
return

SSOK_WorkTools_AdminCalendarSettings:
    SSOK_AdminCalendar_ShowSettings()
return

SSOK_WorkTools_BudgetDashboard:
    ; 예산 Dashboard의 실제 기능은 ssok_tool_expense.ahk에 둡니다.
    SSOK_ToolDynamicLabel := "SSOK_Expense_Tools_BudgetDashboard"
    if IsLabel(SSOK_ToolDynamicLabel)
        Gosub, %SSOK_ToolDynamicLabel%
return

SSOK_OpenSettingsMenu:
    currentKey := SSOK_GetGeminiApiKey()
    apiStatus := (currentKey != "") ? "등록됨" : "미등록"
    Gui, SSOKSettings:Destroy
    Gui, SSOKSettings:New, +AlwaysOnTop +ToolWindow, Setup & Update
    Gui, SSOKSettings:Color, F8FAFC
    Gui, SSOKSettings:Margin, 20, 16
    Gui, SSOKSettings:Font, s13 Bold c0F4C81, 맑은 고딕
    Gui, SSOKSettings:Add, Text, w400, Setup && Update

    ; 1) 업데이트(UPDATE)
    Gui, SSOKSettings:Add, Progress, x20 y+10 w400 h1 +Disabled BackgroundD5E0EC cD5E0EC, 100
    Gui, SSOKSettings:Font, s10 Bold c1E293B, 맑은 고딕
    Gui, SSOKSettings:Add, Text, x20 y+10 w400, 1) 업데이트 (UPDATE)
    localFile := FileExist(A_ScriptDir . "\ssok.ahk") ? A_ScriptDir . "\ssok.ahk" : A_ScriptDir . "\ssok.exe"
    FileGetTime, localRaw, %localFile%, M
    FormatTime, localVer, %localRaw%, yyyy-MM-dd
    IniRead, latestSha, % A_ScriptDir . "\ssok.ini", Update, LastSeenSha, __EMPTY__
    latestVer := (latestSha = "__EMPTY__" || latestSha = "ERROR" || latestSha = "") ? "업데이트 시 확인" : latestSha
    Gui, SSOKSettings:Font, s9 Norm c475569, 맑은 고딕
    Gui, SSOKSettings:Add, Text, x20 y+4 w270, 현재 버전: %localVer%  /  최신: %latestVer%
    Gui, SSOKSettings:Add, Button, x300 yp-4 w120 h30 gSSOK_Settings_RunUpdate, 업데이트 실행

    ; 2) GOOGLE API
    Gui, SSOKSettings:Add, Progress, x20 y+12 w400 h1 +Disabled BackgroundD5E0EC cD5E0EC, 100
    Gui, SSOKSettings:Font, s10 Bold c1E293B, 맑은 고딕
    Gui, SSOKSettings:Add, Text, x20 y+10 w400, 2) GOOGLE API (Gemini)  —  상태: %apiStatus%
    Gui, SSOKSettings:Font, s9 Norm c475569, 맑은 고딕
    curModel := SSOK_GetGeminiModel()
    Gui, SSOKSettings:Add, Edit, x20 y+6 w305 h26 vSSOK_SettingsApiEdit, %currentKey%
    Gui, SSOKSettings:Add, Button, x332 yp-1 w88 h28 gSSOK_Settings_SaveApiInline, 저장
    Gui, SSOKSettings:Add, Text, x20 y+8 w60, AI 모델:
    Gui, SSOKSettings:Add, DropDownList, x82 yp-4 w220 vSSOK_SettingsModelChoice, gemini-2.5-pro|gemini-2.5-flash|gemini-2.0-flash
    GuiControl, SSOKSettings:ChooseString, SSOK_SettingsModelChoice, %curModel%

    ; 3) Browser & K-Edufine 연동 (CDP 기본 + Extension 선택)
    browserMode := SSOK_GetBrowserMode()
    isCdp := (browserMode != "EXT")
    if (isCdp && !FileExist(A_Desktop . "\SSOK 업무 브라우저.lnk"))
        SSOK_CreateCdpShortcuts()
    Gui, SSOKSettings:Add, Progress, x20 y+12 w400 h1 +Disabled BackgroundD5E0EC cD5E0EC, 100
    Gui, SSOKSettings:Font, s10 Bold c1E293B, 맑은 고딕
    Gui, SSOKSettings:Add, Text, x20 y+10 w400, 3) 브라우저 && K-에듀파인 연동
    Gui, SSOKSettings:Font, s9 Bold c0F4C81, 맑은 고딕
    Gui, SSOKSettings:Add, Radio, % "x26 y+8 w260 vSSOK_SettingsModeCdp gSSOK_Settings_SetModeCdp " . (isCdp ? "Checked" : ""), CDP (전용 브라우저 · 기본)
    Gui, SSOKSettings:Add, Button, x290 yp-4 w130 h28 gSSOK_Settings_OpenCdpBrowser, 전용 브라우저 열기
    Gui, SSOKSettings:Font, s9 Norm c334155, 맑은 고딕
    Gui, SSOKSettings:Add, Radio, % "x26 y+10 w300 vSSOK_SettingsModeExt gSSOK_Settings_SetModeExt " . (!isCdp ? "Checked" : ""), 확장 Extension
    Gui, SSOKSettings:Add, Text, x44 y+8 w240, Microsoft Edge  (edge://extensions/)
    Gui, SSOKSettings:Add, Button, x290 yp-5 w130 h28 gSSOK_Settings_InstallEdge, 설치 / 관리
    Gui, SSOKSettings:Add, Text, x44 y+10 w240, Google Chrome   (chrome://extensions/)
    Gui, SSOKSettings:Add, Button, x290 yp-5 w130 h28 gSSOK_Settings_InstallChrome, 설치 / 관리
    Gui, SSOKSettings:Font, s8 Norm c64748B, 맑은 고딕
    Gui, SSOKSettings:Add, Text, x20 y+10 w400, · CDP: Win+2·3·4·5 직접 연결 / Win+9 쇼핑몰 대조: Extension 모드 사용
    Gui, SSOKSettings:Font, s9 Norm, 맑은 고딕
    Gui, SSOKSettings:Add, Button, x20 y+10 w140 h30 gSSOK_Settings_CopyExtPath, 폴더 경로 복사
    Gui, SSOKSettings:Add, Button, x168 yp w100 h30 gSSOK_Settings_OpenExtFolder, 폴더 열기
    Gui, SSOKSettings:Add, Button, x320 yp w100 h30 gSSOKSettingsGuiClose, 닫기
    Gui, SSOKSettings:Show, AutoSize Center
return

SSOK_GetBrowserMode()
{
    IniRead, mode, % A_ScriptDir . "\ssok.ini", Browser, Mode, __EMPTY__
    if (mode = "__EMPTY__" || mode = "ERROR" || Trim(mode) = "")
        return "CDP"
    return (Trim(mode) = "EXT") ? "EXT" : "CDP"
}

SSOK_IsCdpBrowserRunning()
{
    try
    {
        http := ComObjCreate("WinHttp.WinHttpRequest.5.1")
        http.SetTimeouts(250, 250, 300, 300)
        http.Open("GET", "http://127.0.0.1:9222/json/version", false)
        http.Send()
        return (http.Status = 200)
    }
    catch
        return false
}

SSOK_FindCdpBrowserExe()
{
    RegRead, progId, HKCU\Software\Microsoft\Windows\Shell\Associations\UrlAssociations\https\UserChoice, ProgId
    edgeList := [A_ProgramFiles . "\Microsoft\Edge\Application\msedge.exe"
        , "C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"]
    chromeList := [A_ProgramFiles . "\Google\Chrome\Application\chrome.exe"
        , "C:\Program Files (x86)\Google\Chrome\Application\chrome.exe"]
    firstList := InStr(progId, "Chrome") ? chromeList : edgeList
    secondList := InStr(progId, "Chrome") ? edgeList : chromeList
    for _, exe in firstList
        if FileExist(exe)
            return exe
    for _, exe in secondList
        if FileExist(exe)
            return exe
    return InStr(progId, "Chrome") ? "chrome.exe" : "msedge.exe"
}

SSOK_LaunchCdpBrowser(url := "https://sje.eduptl.kr/")
{
    if SSOK_IsCdpBrowserRunning()
    {
        if WinExist("ahk_exe msedge.exe")
            WinActivate, ahk_exe msedge.exe
        else if WinExist("ahk_exe chrome.exe")
            WinActivate, ahk_exe chrome.exe
        return true
    }
    exe := SSOK_FindCdpBrowserExe()
    EnvGet, localAppData, LOCALAPPDATA
    profileDir := localAppData . "\SSOK\CDPProfile"
    if !FileExist(profileDir)
        FileCreateDir, %profileDir%
    args := "--remote-debugging-port=9222 --user-data-dir=""" . profileDir . """"
    if (url != "")
        args .= " """ . url . """"
    Run, "%exe%" %args%,, UseErrorLevel
    return !ErrorLevel
}

SSOK_CreateCdpShortcuts()
{
    exe := SSOK_FindCdpBrowserExe()
    EnvGet, localAppData, LOCALAPPDATA
    profileDir := localAppData . "\SSOK\CDPProfile"
    if !FileExist(profileDir)
        FileCreateDir, %profileDir%
    ssokTarget := A_IsCompiled ? A_ScriptFullPath : A_AhkPath
    icoPath := SSOK_EnsureMainIcon()
    try
    {
        ws := ComObjCreate("WScript.Shell")
        sc1 := ws.CreateShortcut(A_Desktop . "\SSOK.lnk")
        sc1.TargetPath := ssokTarget
        sc1.Arguments := A_IsCompiled ? "" : Chr(34) . A_ScriptFullPath . Chr(34)
        sc1.WorkingDirectory := A_ScriptDir
        sc1.Description := "SSOK 에듀파인 업무도우미"
        if (icoPath != "")
            sc1.IconLocation := icoPath
        sc1.Save()

        sc2 := ws.CreateShortcut(A_Desktop . "\SSOK 업무 브라우저.lnk")
        sc2.TargetPath := exe
        sc2.Arguments := "--remote-debugging-port=9222 --user-data-dir=""" . profileDir . """ ""https://sje.eduptl.kr/"""
        sc2.WorkingDirectory := A_ScriptDir
        sc2.Description := "SSOK 전용 업무 브라우저 (CDP)"
        if (icoPath != "")
            sc2.IconLocation := SSOK_EnsureBusinessBrowserIcon()
        sc2.Save()
        return true
    }
    catch
        return false
}
SSOK_Settings_SetModeCdp:
    IniWrite, CDP, % A_ScriptDir . "\ssok.ini", Browser, Mode
    SSOK_CreateCdpShortcuts()
    MsgBox, 64, Setup && Update, CDP (전용 브라우저) 모드로 설정했습니다.`n바탕화면에 [SSOK]와 [SSOK 업무 브라우저] 아이콘을 생성했습니다.
return

SSOK_Settings_SetModeExt:
    IniWrite, EXT, % A_ScriptDir . "\ssok.ini", Browser, Mode
    MsgBox, 64, Setup && Update, 확장 Extension 모드로 설정했습니다.
return

SSOK_Settings_OpenCdpBrowser:
    if !SSOK_LaunchCdpBrowser()
        MsgBox, 48, Setup && Update, 전용 브라우저를 실행하지 못했습니다.
return

SSOK_Settings_InstallEdge:
    SSOK_SettingsOpenBrowserExt("msedge.exe", "edge://extensions/")
return

SSOK_Settings_InstallChrome:
    SSOK_SettingsOpenBrowserExt("chrome.exe", "chrome://extensions/")
return

SSOK_Settings_CopyExtPath:
    extDir := A_ScriptDir . "\extention"
    Clipboard := extDir
    MsgBox, 64, Setup && Update, 폴더 경로를 복사했습니다.`n%extDir%
return

SSOK_Settings_OpenExtFolder:
    extDir := A_ScriptDir . "\extention"
    if FileExist(extDir)
        Run, explorer.exe "%extDir%"
    else
        MsgBox, 48, Setup && Update, extention 폴더를 찾을 수 없습니다.`n%extDir%
return

SSOK_SettingsOpenBrowserExt(browserExe, extUrl)
{
    extDir := A_ScriptDir . "\extention"
    Clipboard := extUrl
    Run, %browserExe%,, UseErrorLevel
    if ErrorLevel
    {
        MsgBox, 48, Setup && Update, %browserExe% 브라우저를 실행하지 못했습니다.
        return
    }
    Sleep, 1800
    SendInput, ^l
    Sleep, 120
    SendInput, ^v{Enter}
    Sleep, 250
    Clipboard := extDir
    if FileExist(extDir)
        Run, explorer.exe "%extDir%"
}
SSOK_Settings_RunUpdate:
    Gui, SSOKSettings:Destroy
    Gosub, SSOK_WorkTools_Update
return

SSOK_Settings_OpenBrowserMgr:
    Gui, SSOKSettings:Destroy
    Gosub, SSOK_ManageEduBrowser
return

SSOK_Settings_SaveApiInline:
    GuiControlGet, newKey, SSOKSettings:, SSOK_SettingsApiEdit
    GuiControlGet, newModel, SSOKSettings:, SSOK_SettingsModelChoice
    newKey := Trim(newKey)
    newModel := Trim(newModel)
    IniWrite, %newKey%, % A_ScriptDir . "\ssok.ini", AI, GeminiApiKey
    if (newModel != "")
        IniWrite, %newModel%, % A_ScriptDir . "\ssok.ini", AI, GeminiModel
    if (newKey != "")
        MsgBox, 64, Setup && Update, Gemini API 키가 저장되었습니다.
    else
        MsgBox, 64, Setup && Update, Gemini API 키가 해제되었습니다.
    Gosub, SSOK_OpenSettingsMenu
return
SSOKSettingsGuiEscape:
SSOKSettingsGuiClose:
    Gui, SSOKSettings:Destroy
return

SSOK_GetGeminiApiKey()
{
    IniRead, apiKey, % A_ScriptDir . "\ssok.ini", AI, GeminiApiKey, __EMPTY__
    if (apiKey = "__EMPTY__" || apiKey = "ERROR")
        return ""
    return Trim(apiKey)
}

SSOK_GetGeminiModel()
{
    IniRead, mdl, % A_ScriptDir . "\ssok.ini", AI, GeminiModel, __EMPTY__
    if (mdl = "__EMPTY__" || mdl = "ERROR" || Trim(mdl) = "")
        return "gemini-2.5-pro"
    return Trim(mdl)
}

SSOK_GetGeminiModelChain()
{
    selected := SSOK_GetGeminiModel()
    all := ["gemini-2.5-pro", "gemini-2.5-flash", "gemini-2.0-flash"]
    chain := [selected]
    for _, m in all
        if (m != selected)
            chain.Push(m)
    return chain
}

SSOK_CallGeminiVision(imagePath, prompt)
{
    apiKey := SSOK_GetGeminiApiKey()
    if (apiKey = "" || !FileExist(imagePath))
        return ""
    try
    {
        stream := ComObjCreate("ADODB.Stream")
        stream.Type := 1
        stream.Open()
        stream.LoadFromFile(imagePath)
        bytes := stream.Read()
        stream.Close()
        xml := ComObjCreate("MSXML2.DOMDocument.6.0")
        node := xml.createElement("b64")
        node.dataType := "bin.base64"
        node.nodeTypedValue := bytes
        imgB64 := RegExReplace(node.text, "\s+", "")
        escaped := StrReplace(prompt, "\", "\\")
        escaped := StrReplace(escaped, """", "\""")
        escaped := StrReplace(escaped, "`r", "")
        escaped := StrReplace(escaped, "`n", "\n")
        body := "{""contents"":[{""parts"":[{""text"":""" . escaped . """},{""inline_data"":{""mime_type"":""image/png"",""data"":""" . imgB64 . """}}]}]}"
        for _, modelName in SSOK_GetGeminiModelChain()
        {
            url := "https://generativelanguage.googleapis.com/v1beta/models/" . modelName . ":generateContent?key=" . apiKey
            http := ComObjCreate("WinHttp.WinHttpRequest.5.1")
            http.SetTimeouts(5000, 5000, 20000, 20000)
            http.Open("POST", url, false)
            http.SetRequestHeader("Content-Type", "application/json; charset=UTF-8")
            http.Send(body)
            if (http.Status != 200)
                continue
            if RegExMatch(http.ResponseText, """text""\s*:\s*""((?:\\.|[^""\\])*)""", m)
            {
                out := m1
                out := StrReplace(out, "\n", "`r`n")
                out := StrReplace(out, "\t", "`t")
                out := StrReplace(out, "\""", """")
                out := StrReplace(out, "\\", "\")
                return Trim(out)
            }
        }
    }
    catch
        return ""
    return ""
}
SSOK_CallGeminiText(prompt)
{
    apiKey := SSOK_GetGeminiApiKey()
    if (apiKey = "")
    {
        MsgBox, 48, SSOK AI, Gemini API 키가 등록되지 않았습니다.`n[업무용 도구 → SSOK 환경설정 → 2) API 등록]에서 키를 먼저 등록해 주세요.
        return ""
    }
    url := "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash:generateContent?key=" . apiKey
    escaped := StrReplace(prompt, "\", "\\")
    escaped := StrReplace(escaped, """", "\""")
    escaped := StrReplace(escaped, "`r", "")
    escaped := StrReplace(escaped, "`n", "\n")
    body := "{""contents"":[{""parts"":[{""text"":""" . escaped . """}]}]}"
    try
    {
        http := ComObjCreate("WinHttp.WinHttpRequest.5.1")
        http.Open("POST", url, false)
        http.SetRequestHeader("Content-Type", "application/json; charset=UTF-8")
        http.Send(body)
        if (http.Status != 200)
            return ""
        resp := http.ResponseText
        if RegExMatch(resp, """text""\s*:\s*""((?:\\.|[^""\\])*)""", m)
        {
            out := m1
            out := StrReplace(out, "\n", "`r`n")
            out := StrReplace(out, "\""", """")
            out := StrReplace(out, "\\", "\")
            return out
        }
    }
    catch
        return ""
    return ""
}
SSOK_CheckMonthlyUpdate()
{
    iniPath := A_ScriptDir . "\ssok.ini"
    curMonth := A_YYYY . A_MM
    IniRead, lastMonth, %iniPath%, Update, LastCheckMonth, % ""
    if (lastMonth = curMonth)
        return
    IniWrite, %curMonth%, %iniPath%, Update, LastCheckMonth
    try
    {
        http := ComObjCreate("WinHttp.WinHttpRequest.5.1")
        http.SetTimeouts(2000, 2000, 3000, 3000)
        http.Open("GET", "https://api.github.com/repos/imyungho-sjeai/ssok4edu/commits?per_page=1", false)
        http.SetRequestHeader("User-Agent", "SSOK4EDU")
        http.Send()
        if (http.Status != 200)
            return
        if RegExMatch(http.ResponseText, """sha""\s*:\s*""([0-9a-f]{7})", m)
        {
            latestSha := m1
            IniRead, seenSha, %iniPath%, Update, LastSeenSha, % ""
            IniWrite, %latestSha%, %iniPath%, Update, LastSeenSha
            if (seenSha != "" && seenSha != latestSha)
            {
                MsgBox, 36, SSOK 업데이트 알림, GitHub에 새 버전이 등록되었습니다.`n지금 업데이트를 실행할까요?
                IfMsgBox, Yes
                    Gosub, SSOK_WorkTools_Update
            }
        }
    }
    catch
        return
}
SSOK_ManageEduBrowser:
    if WinExist("쏙  |  에듀파인 연결 관리 ahk_exe powershell.exe") {
        WinRestore
        WinActivate
        return
    }
    b64 := ""
    b64 .= "77u/cGFyYW0oW3N3aXRjaF0kQ2hlY2tPbmx5KQokRXJyb3JBY3Rpb25QcmVmZXJlbmNlPSdTdG9wJwpBZGQtVHlwZSAtQXNzZW1ibHlOYW1lIFN5c3RlbS5X"
    b64 .= "aW5kb3dzLkZvcm1zLFN5c3RlbS5EcmF3aW5nLFN5c3RlbS5XZWIuRXh0ZW5zaW9ucwokZmlsZXM9J21hbmlmZXN0Lmpzb24nLCdlbmdpbmUuanMnLCdrZXku"
    b64 .= "anMnLCd3b3JrZXIuanMnLCdyZXN0b3JlLmpzJywnY2hlY2suaHRtbCcsJ2NoZWNrLmpzJywnc2hvcC5odG1sJywnc2hvcC5qcycsJ2NhcnQuanMnLCdvcmRl"
    b64 .= "ci5qcycsJ3Jldmlldy5qcycKJGV4dGVuc2lvbklkPSdpZ21wZmFjbG9oZWJwaGNmaWZrbWNhbGhuZWhhbmlpbScKJHNvdXJjZT0naHR0cHM6Ly9yYXcuZ2l0"
    b64 .= "aHVidXNlcmNvbnRlbnQuY29tL2lteXVuZ2hvLXNqZWFpL3Nzb2s0ZWR1L21haW4vU1NPSy1FZGdlLUNocm9tZScKJHNoYXJlZD1Kb2luLVBhdGggJFBTU2Ny"
    b64 .= "aXB0Um9vdCAnZXh0ZW50aW9uJwokcGVyc29uYWw9Sm9pbi1QYXRoICRlbnY6TE9DQUxBUFBEQVRBICdTU09LXGV4dGVudGlvbicKJHNlcmlhbGl6ZXI9TmV3"
    b64 .= "LU9iamVjdCBTeXN0ZW0uV2ViLlNjcmlwdC5TZXJpYWxpemF0aW9uLkphdmFTY3JpcHRTZXJpYWxpemVyCiRzZXJpYWxpemVyLk1heEpzb25MZW5ndGg9MzM1"
    b64 .= "NTQ0MzIKCmZ1bmN0aW9uIFJlYWQtSnNvbkZpbGUoJGZpbGUpewogICAgJHNlcmlhbGl6ZXIuRGVzZXJpYWxpemVPYmplY3QoW0lPLkZpbGVdOjpSZWFkQWxs"
    b64 .= "VGV4dCgkZmlsZSkpCn0KZnVuY3Rpb24gR2V0LVBhY2thZ2VWZXJzaW9uKCRmb2xkZXIpewogICAgdHJ5IHsKICAgICAgICBmb3JlYWNoKCRuYW1lIGluICRm"
    b64 .= "aWxlcyl7CiAgICAgICAgICAgIGlmKChHZXQtSXRlbSAtTGl0ZXJhbFBhdGggKEpvaW4tUGF0aCAkZm9sZGVyICRuYW1lKSkuTGVuZ3RoIC1sdCAxKXtyZXR1"
    b64 .= "cm59CiAgICAgICAgfQogICAgICAgICRtPVJlYWQtSnNvbkZpbGUgKEpvaW4tUGF0aCAkZm9sZGVyICdtYW5pZmVzdC5qc29uJykKICAgICAgICAkaGFzaD1b"
    b64 .= "U2VjdXJpdHkuQ3J5cHRvZ3JhcGh5LlNIQTI1Nl06OkNyZWF0ZSgpCiAgICAgICAgdHJ5IHskYnl0ZXM9JGhhc2guQ29tcHV0ZUhhc2goW0NvbnZlcnRdOjpG"
    b64 .= "cm9tQmFzZTY0U3RyaW5nKCRtLmtleSkpfQogICAgICAgIGZpbmFsbHkgeyRoYXNoLkRpc3Bvc2UoKX0KICAgICAgICAkaWQ9LWpvaW4gKCRieXRlc1swLi4x"
    b64 .= "NV0gfCBGb3JFYWNoLU9iamVjdCB7W2NoYXJdKDk3KygkXyAtc2hyIDQpKTtbY2hhcl0oOTcrKCRfIC1iYW5kIDE1KSl9KQogICAgICAgIGlmKCRpZCAtY2Vx"
    b64 .= "ICRleHRlbnNpb25JZCAtYW5kICRtLm1hbmlmZXN0X3ZlcnNpb24gLWVxIDMpe3JldHVybiBbdmVyc2lvbl0kbS52ZXJzaW9ufQogICAgfSBjYXRjaCB7cmV0"
    b64 .= "dXJufQp9CmZ1bmN0aW9uIEluaXRpYWxpemUtUGFja2FnZSB7CiAgICBpZihHZXQtUGFja2FnZVZlcnNpb24gJHNoYXJlZCl7cmV0dXJuICRzaGFyZWR9CiAg"
    b64 .= "ICBpZihHZXQtUGFja2FnZVZlcnNpb24gJHBlcnNvbmFsKXtyZXR1cm4gJHBlcnNvbmFsfQogICAgJHBhcmVudD1TcGxpdC1QYXRoICRwZXJzb25hbAogICAg"
    b64 .= "W3ZvaWRdW0lPLkRpcmVjdG9yeV06OkNyZWF0ZURpcmVjdG9yeSgkcGFyZW50KQogICAgJHN0YWdlPUpvaW4tUGF0aCAkcGFyZW50IChbZ3VpZF06Ok5ld0d1"
    b64 .= "aWQoKS5Ub1N0cmluZygpKQogICAgW3ZvaWRdW0lPLkRpcmVjdG9yeV06OkNyZWF0ZURpcmVjdG9yeSgkc3RhZ2UpCiAgICB0cnkgewogICAgICAgIGZvcmVh"
    b64 .= "Y2goJG5hbWUgaW4gJGZpbGVzKXsKICAgICAgICAgICAgSW52b2tlLVdlYlJlcXVlc3QgLVVzZUJhc2ljUGFyc2luZyAtVXJpICIkc291cmNlLyRuYW1lIiAt"
    b64 .= "VGltZW91dFNlYyAxNSAtT3V0RmlsZSAoSm9pbi1QYXRoICRzdGFnZSAkbmFtZSkKICAgICAgICB9CiAgICAgICAgaWYoIShHZXQtUGFja2FnZVZlcnNpb24g"
    b64 .= "JHN0YWdlKSl7dGhyb3cgJ+2ZleyepSDtlITroZzqt7jrnqgg7YyM7J287J2EIO2ZleyduO2VoCDsiJgg7JeG7Iq164uI64ukLid9CiAgICAgICAgW3ZvaWRd"
    b64 .= "W0lPLkRpcmVjdG9yeV06OkNyZWF0ZURpcmVjdG9yeSgkcGVyc29uYWwpCiAgICAgICAgZm9yZWFjaCgkbmFtZSBpbiAkZmlsZXMpe1tJTy5GaWxlXTo6Q29w"
    b64 .= "eSgoSm9pbi1QYXRoICRzdGFnZSAkbmFtZSksKEpvaW4tUGF0aCAkcGVyc29uYWwgJG5hbWUpLCR0cnVlKX0KICAgICAgICByZXR1cm4gJHBlcnNvbmFsCiAg"
    b64 .= "ICB9IGZpbmFsbHkgewogICAgICAgIGZvcmVhY2goJG5hbWUgaW4gJGZpbGVzKXtbSU8uRmlsZV06OkRlbGV0ZSgoSm9pbi1QYXRoICRzdGFnZSAkbmFtZSkp"
    b64 .= "fQogICAgICAgIFtJTy5EaXJlY3RvcnldOjpEZWxldGUoJHN0YWdlKQogICAgfQp9CmZ1bmN0aW9uIEZpbmQtQnJvd3NlcigkZXhlLCRyZWxhdGl2ZSl7CiAg"
    b64 .= "ICBmb3JlYWNoKCRyb290IGluICdIS0NVOicsJ0hLTE06Jyl7CiAgICAgICAgJGtleT1HZXQtSXRlbSAtTGl0ZXJhbFBhdGggIiRyb290XFNvZnR3YXJlXE1p"
    b64 .= "Y3Jvc29mdFxXaW5kb3dzXEN1cnJlbnRWZXJzaW9uXEFwcCBQYXRoc1wkZXhlLmV4ZSIgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWUKICAgICAgICBp"
    b64 .= "Zigka2V5KXsKICAgICAgICAgICAgJHBhdGg9KFtzdHJpbmddJGtleS5HZXRWYWx1ZSgnJykpLlRyaW0oJyInKQogICAgICAgICAgICBpZihbSU8uRmlsZV06"
    b64 .= "OkV4aXN0cygkcGF0aCkpe3JldHVybiAkcGF0aH0KICAgICAgICB9CiAgICB9CiAgICBmb3JlYWNoKCRyb290IGluICRlbnY6TE9DQUxBUFBEQVRBLCRlbnY6"
    b64 .= "UHJvZ3JhbUZpbGVzLCR7ZW52OlByb2dyYW1GaWxlcyh4ODYpfSl7CiAgICAgICAgaWYoJHJvb3QpewogICAgICAgICAgICAkcGF0aD1Kb2luLVBhdGggJHJv"
    b64 .= "b3QgIiRyZWxhdGl2ZVxBcHBsaWNhdGlvblwkZXhlLmV4ZSIKICAgICAgICAgICAgaWYoW0lPLkZpbGVdOjpFeGlzdHMoJHBhdGgpKXtyZXR1cm4gJHBhdGh9"
    b64 .= "CiAgICAgICAgfQogICAgfQp9CmZ1bmN0aW9uIEdldC1SZWdpc3RyYXRpb24oJHJvb3QpewogICAgIyBSZWFkIHRoZSBsYXN0IHVzZWQgcHJvZmlsZSBvbmx5"
    b64 .= "LiBOZXZlciBtb2RpZnkgYnJvd3NlciBwcmVmZXJlbmNlcy4KICAgIHRyeSB7CiAgICAgICAgJHByb2ZpbGU9KFJlYWQtSnNvbkZpbGUgKEpvaW4tUGF0aCAk"
    b64 .= "cm9vdCAnTG9jYWwgU3RhdGUnKSkucHJvZmlsZS5sYXN0X3VzZWQKICAgICAgICBpZighJHByb2ZpbGUpeyRwcm9maWxlPSdEZWZhdWx0J30KICAgICAgICBp"
    b64 .= "ZigkcHJvZmlsZSAtbm90bWF0Y2ggJ14oRGVmYXVsdHxQcm9maWxlIFxkKykkJyl7cmV0dXJuICftlITroZztlYQg7ZmV7J24IO2VhOyalCd9CiAgICAgICAg"
    b64 .= "JHJlYWQ9JGZhbHNlCiAgICAgICAgZm9yZWFjaCgkZmlsZSBpbiAnU2VjdXJlIFByZWZlcmVuY2VzJywnUHJlZmVyZW5jZXMnKXsKICAgICAgICAgICAgJHBh"
    b64 .= "dGg9Sm9pbi1QYXRoICRyb290ICIkcHJvZmlsZVwkZmlsZSIKICAgICAgICAgICAgaWYoIVtJTy5GaWxlXTo6RXhpc3RzKCRwYXRoKSl7Y29udGludWV9CiAg"
    b64 .= "ICAgICAgICAgICRwcmVmcz1SZWFkLUpzb25GaWxlICRwYXRoCiAgICAgICAgICAgICRlbnRyaWVzPSRwcmVmcy5leHRlbnNpb25zLnNldHRpbmdzCiAgICAg"
    b64 .= "ICAgICAgIGlmKCEkZW50cmllcyl7Y29udGludWV9CiAgICAgICAgICAgICRyZWFkPSR0cnVlCiAgICAgICAgICAgICRlbnRyeT0kZW50cmllc1skZXh0ZW5z"
    b64 .= "aW9uSWRdCiAgICAgICAgICAgIGlmKCEkZW50cnkpe2NvbnRpbnVlfQogICAgICAgICAgICBpZigoJGVudHJ5LkNvbnRhaW5zS2V5KCdzdGF0ZScpIC1hbmQg"
    b64 .= "JGVudHJ5LnN0YXRlIC1lcSAwKSAtb3IgKCRlbnRyeS5kaXNhYmxlX3JlYXNvbnMgLWFuZCBAKCRlbnRyeS5kaXNhYmxlX3JlYXNvbnMpLkNvdW50IC1ndCAw"
    b64 .= "KSl7CiAgICAgICAgICAgICAgICByZXR1cm4gIiRwcm9maWxlIMK3IOyCrOyaqSDshKTsoJUg7ZmV7J24IgogICAgICAgICAgICB9CiAgICAgICAgICAgIHJl"
    b64 .= "dHVybiAiJHByb2ZpbGUgwrcg65Ox66Gd65CoIgogICAgICAgIH0KICAgICAgICBpZigkcmVhZCl7cmV0dXJuICIkcHJvZmlsZSDCtyDrk7HroZ0g66+47ZmV"
    b64 .= "7J24In0KICAgIH0gY2F0Y2gge30KICAgIHJldHVybiAn67iM65287Jqw7KCA7JeQ7IScIO2ZleyduCcKfQokcm93cz1AKAogICAgQHtuYW1lPSdNaWNyb3Nv"
    b64 .= "ZnQgRWRnZSc7ZXhlPSdtc2VkZ2UnO3JlbGF0aXZlPSdNaWNyb3NvZnRcRWRnZSc7dXJsPSdlZGdlOi8vZXh0ZW5zaW9ucy8nfSwKICAgIEB7bmFtZT0nR29v"
    b64 .= "Z2xlIENocm9tZSc7ZXhlPSdjaHJvbWUnO3JlbGF0aXZlPSdHb29nbGVcQ2hyb21lJzt1cmw9J2Nocm9tZTovL2V4dGVuc2lvbnMvJ30KKQpmb3JlYWNoKCRy"
    b64 .= "b3cgaW4gJHJvd3MpewogICAgJHJvdy5wYXRoPUZpbmQtQnJvd3NlciAkcm93LmV4ZSAkcm93LnJlbGF0aXZlCiAgICAkcm93LnJvb3Q9Sm9pbi1QYXRoICRl"
    b64 .= "bnY6TE9DQUxBUFBEQVRBICgkcm93LnJlbGF0aXZlKydcVXNlciBEYXRhJykKfQppZigkQ2hlY2tPbmx5KXsKICAgIGZvcmVhY2goJHJvdyBpbiAkcm93cyl7"
    b64 .= "V3JpdGUtT3V0cHV0ICgkcm93Lm5hbWUrJyAnK1tib29sXSRyb3cucGF0aCsnICcrKEdldC1SZWdpc3RyYXRpb24gJHJvdy5yb290KSl9CiAgICBXcml0ZS1P"
    b64 .= "dXRwdXQgKEdldC1QYWNrYWdlVmVyc2lvbiAkc2hhcmVkKQp9CgpbV2luZG93cy5Gb3Jtcy5BcHBsaWNhdGlvbl06OkVuYWJsZVZpc3VhbFN0eWxlcygpCiRm"
    b64 .= "b3JtPU5ldy1PYmplY3QgV2luZG93cy5Gb3Jtcy5Gb3JtCiRmb3JtLlRleHQ9J+yPmSAgfCAg7JeQ65OA7YyM7J24IOyXsOqysCDqtIDrpqwnCiRmb3JtLkZv"
    b64 .= "bnQ9TmV3LU9iamVjdCBEcmF3aW5nLkZvbnQoJ01hbGd1biBHb3RoaWMnLDEwKQokZm9ybS5BdXRvU2NhbGVNb2RlPSdEcGknCiRmb3JtLkNsaWVudFNpemU9"
    b64 .= "TmV3LU9iamVjdCBEcmF3aW5nLlNpemUoNTY4LDQzOCkKJGZvcm0uU3RhcnRQb3NpdGlvbj0nQ2VudGVyU2NyZWVuJwokZm9ybS5Gb3JtQm9yZGVyU3R5bGU9"
    b64 .= "J0ZpeGVkRGlhbG9nJwokZm9ybS5NYXhpbWl6ZUJveD0kZmFsc2UKJGZvcm0uQmFja0NvbG9yPVtEcmF3aW5nLkNvbG9yXTo6V2hpdGUKZnVuY3Rpb24gQWRk"
    b64 .= "LUNvbnRyb2woJHR5cGUsJHRleHQsJHgsJHksJHcsJGgpewogICAgJGM9TmV3LU9iamVjdCAiV2luZG93cy5Gb3Jtcy4kdHlwZSIKICAgICRjLlRleHQ9JHRl"
    b64 .= "eHQKICAgICRjLlNldEJvdW5kcygkeCwkeSwkdywkaCkKICAgIGlmKCR0eXBlIC1lcSAnQnV0dG9uJyl7JGMuVXNlVmlzdWFsU3R5bGVCYWNrQ29sb3I9JHRy"
    b64 .= "dWV9CiAgICAkZm9ybS5Db250cm9scy5BZGQoJGMpCiAgICByZXR1cm4gJGMKfQokdGl0bGU9QWRkLUNvbnRyb2wgTGFiZWwgJ+yXkOuTgO2MjOyduCDsl7Dq"
    b64 .= "srAg6rSA66asJyAyMiAxNiAzMjAgMzQKJHRpdGxlLkZvbnQ9TmV3LU9iamVjdCBEcmF3aW5nLkZvbnQoJ01hbGd1biBHb3RoaWMnLDE1LFtEcmF3aW5nLkZv"
    b64 .= "bnRTdHlsZV06OkJvbGQpCiR0aXRsZS5Gb3JlQ29sb3I9W0RyYXdpbmcuQ29sb3JdOjpGcm9tQXJnYigwLDg1LDEzNSkKJHJlZnJlc2g9QWRkLUNvbnRyb2wg"
    b64 .= "QnV0dG9uICfsg4Htg5wg7IOI66Gc6rOg7LmoJyA0MDUgMTYgMTQwIDM0CiRudWxsPUFkZC1Db250cm9sIExhYmVsICfsl4XrrLTsl5Ag7IKs7Jqp7ZWY64qU"
    b64 .= "IOu4jOudvOyasOyggOuniOuLpCDtlZwg67KI7JSpIOuTseuhne2VmOyEuOyalC4nIDI0IDU4IDUyNSAyNQokeT05MQpmb3JlYWNoKCRyb3cgaW4gJHJvd3Mp"
    b64 .= "ewogICAgJG51bGw9QWRkLUNvbnRyb2wgTGFiZWwgJHJvdy5uYW1lIDI0ICgkeSs4KSAxNTAgMjcKICAgICRyb3cubGFiZWw9QWRkLUNvbnRyb2wgTGFiZWwg"
    b64 .= "JycgMTc4ICgkeSs4KSAyMjEgMjcKICAgICRyb3cuYnV0dG9uPUFkZC1Db250cm9sIEJ1dHRvbiAn7ISk7LmYIC8g6rSA66asJyA0MDUgJHkgMTQwIDM2CiAg"
    b64 .= "ICAkcm93LmJ1dHRvbi5UYWc9JHJvdy5leGUKICAgICRyb3cuYnV0dG9uLkVuYWJsZWQ9W2Jvb2xdJHJvdy5wYXRoCiAgICAkeSs9NDYKfQokbnVsbD1BZGQt"
    b64 .= "Q29udHJvbCBMYWJlbCAn65Ox66GdIO2RnOyLnOuKlCDstZzqt7wg7ZSE66Gc7ZWEIOq4sOykgOyeheuLiOuLpC4g7Iuk7KCcIOyXsOqysOydgCDsl5Drk4Dt"
    b64 .= "jIzsnbgg7YOt7JeQ7IScIOyPmSDtmZXsnqUg7JWE7J207L2Y7Jy866GcIO2ZleyduO2VmOyEuOyalC4nIDI0IDE4OCA1MjAgNDYKJG5vdGU9QWRkLUNvbnRy"
    b64 .= "b2wgTGFiZWwgJ+yEpOy5mCAvIOq0gOumrOulvCDriITrpbTrqbQg7YyM7J287J2EIOykgOu5hO2VmOqzoCDtj7TrjZQg6rK966Gc66W8IOuzteyCrO2VqeuL"
    b64 .= "iOuLpC4nIDI0IDIzOSA1MjAgNDgKJG5vdGUuRm9yZUNvbG9yPSR0aXRsZS5Gb3JlQ29sb3IKJGd1aWRlPUFkZC1Db250cm9sIExhYmVsICIxLiDtmZXsnqUg"
    b64 .= "7ZmU66m07JeQ7IScIOqwnOuwnOyekCDrqqjrk5zrpbwg7Lyc7IS47JqULmBuMi4g7Je066awIFtleHRlbnRpb25dIO2PtOuNlOulvCDssL3snLzroZwg65Oc"
    b64 .= "656Y6re47ZWY6rGw64KYIOqyveuhnOulvCBDdHJsK1Yg7ZWY7IS47JqULiIgMjQgMjg5IDUyNCA1MgokY29weT1BZGQtQ29udHJvbCBCdXR0b24gJ+2PtOuN"
    b64 .= "lCDqsr3roZwg64uk7IucIOuzteyCrCcgMjIgMzg5IDE2MCAzNAokY29weS5FbmFibGVkPSRmYWxzZQokb3BlbkZvbGRlcj1BZGQtQ29udHJvbCBCdXR0b24g"
    b64 .= "J+2PtOuNlCDsl7TquLAnIDE5MCAzODkgMTEwIDM0CiRvcGVuRm9sZGVyLkVuYWJsZWQ9JGZhbHNlCiRjbG9zZT1BZGQtQ29udHJvbCBCdXR0b24gJ+uLq+q4"
    b64 .= "sCcgNDQ1IDM4OSAxMDAgMzQKJGZvcm0uQ2FuY2VsQnV0dG9uPSRjbG9zZQokY2xvc2UuQWRkX0NsaWNrKHskZm9ybS5DbG9zZSgpfSkKZnVuY3Rpb24gVXBk"
    b64 .= "YXRlLVJlZ2lzdHJhdGlvbiB7CiAgICAkYWxsUmVnaXN0ZXJlZD0kdHJ1ZQogICAgJGhhc0Jyb3dzZXI9JGZhbHNlCiAgICBmb3JlYWNoKCRpdGVtIGluICRy"
    b64 .= "b3dzKXsKICAgICAgICBpZigkaXRlbS5wYXRoKXsKICAgICAgICAgICAgJGhhc0Jyb3dzZXI9JHRydWUKICAgICAgICAgICAgJHN0YXR1cz1HZXQtUmVnaXN0"
    b64 .= "cmF0aW9uICRpdGVtLnJvb3QKICAgICAgICAgICAgJGl0ZW0ubGFiZWwuVGV4dD0kc3RhdHVzCiAgICAgICAgICAgIGlmKCRzdGF0dXMgLW5vdGxpa2UgJyrC"
    b64 .= "tyDrk7HroZ3rkKgnKXskYWxsUmVnaXN0ZXJlZD0kZmFsc2V9CiAgICAgICAgfSBlbHNlIHsKICAgICAgICAgICAgJGl0ZW0ubGFiZWwuVGV4dD0n67iM6528"
    b64 .= "7Jqw7KCAIOuvuOyEpOy5mCcKICAgICAgICB9CiAgICB9CiAgICBpZigkaGFzQnJvd3NlciAtYW5kICRhbGxSZWdpc3RlcmVkKXsKICAgICAgICAkZ3VpZGUu"
    b64 .= "VmlzaWJsZT0kZmFsc2UKICAgICAgICAkbm90ZS5UZXh0PSfrk7HroZ0g7JmE66OMJwogICAgfSBlbHNlIHsKICAgICAgICAkZ3VpZGUuVmlzaWJsZT0kdHJ1"
    b64 .= "ZQogICAgfQp9CiRyZWZyZXNoLkFkZF9DbGljayh7VXBkYXRlLVJlZ2lzdHJhdGlvbn0pCiRmb3JtLkFkZF9TaG93bih7VXBkYXRlLVJlZ2lzdHJhdGlvbn0p"
    b64 .= "CiRmb3JtLkFkZF9BY3RpdmF0ZWQoe2lmKCRmb3JtLlZpc2libGUpe1VwZGF0ZS1SZWdpc3RyYXRpb259fSkKJGNvcHkuQWRkX0NsaWNrKHsKICAgIHRyeSB7"
    b64 .= "W1dpbmRvd3MuRm9ybXMuQ2xpcGJvYXJkXTo6U2V0VGV4dCgkY29weS5UYWcpOyRub3RlLlRleHQ9J+uzteyCrO2VnCDtj7TrjZQg6rK966GcICAnKyRjb3B5"
    b64 .= "LlRhZ30KICAgIGNhdGNoIHskbm90ZS5UZXh0PSfsp4HsoJEg7ISg7YOd7ZWgIO2PtOuNlCAgJyskY29weS5UYWd9Cn0pCiRvcGVuRm9sZGVyLkFkZF9DbGlj"
    b64 .= "ayh7CiAgICB0cnkge1N0YXJ0LVByb2Nlc3MgLUZpbGVQYXRoICdleHBsb3Jlci5leGUnIC1Bcmd1bWVudExpc3QgJG9wZW5Gb2xkZXIuVGFnfQogICAgY2F0"
    b64 .= "Y2ggeyRub3RlLlRleHQ9J+2PtOuNlOulvCDsl7Tsp4Ag66q77ZaI7Iq164uI64ukOiAnKyRvcGVuRm9sZGVyLlRhZ30KfSkKZm9yZWFjaCgkaXRlbSBpbiAk"
    b64 .= "cm93cyl7CiAgICAkaXRlbS5idXR0b24uQWRkX0NsaWNrKHsKICAgICAgICAkZXhlPSR0aGlzLlRhZwogICAgICAgICRzZWxlY3RlZD0kcm93cyB8IFdoZXJl"
    b64 .= "LU9iamVjdCB7JF8uZXhlIC1lcSAkZXhlfQogICAgICAgIHRyeSB7CiAgICAgICAgICAgICRmb3JtLlVzZVdhaXRDdXJzb3I9JHRydWUKICAgICAgICAgICAg"
    b64 .= "JG5vdGUuVGV4dD0n7I+ZIO2ZleyepSDtlITroZzqt7jrnqgg7YyM7J287J2EIOykgOu5hO2VmOqzoCDsnojsirXri4jri6QuJwogICAgICAgICAgICAkZm9y"
    b64 .= "bS5SZWZyZXNoKCkKICAgICAgICAgICAgJGZvbGRlcj1Jbml0aWFsaXplLVBhY2thZ2UKICAgICAgICAgICAgJGNvcHkuVGFnPSRmb2xkZXIKICAgICAgICAg"
    b64 .= "ICAgJGNvcHkuRW5hYmxlZD0kdHJ1ZQogICAgICAgICAgICAkb3BlbkZvbGRlci5UYWc9JGZvbGRlcgogICAgICAgICAgICAkb3BlbkZvbGRlci5FbmFibGVk"
    b64 .= "PSR0cnVlCiAgICAgICAgICAgIFtXaW5kb3dzLkZvcm1zLkNsaXBib2FyZF06OlNldFRleHQoJGZvbGRlcikKICAgICAgICAgICAgJG5vdGUuVGV4dD0i6rK9"
    b64 .= "66GcIOuzteyCrCDsmYTro4wuIOq0gOumrCDtmZTrqbTsnbQg7Je066as7KeAIOyViuycvOuptCDso7zshozssL3sl5Ag7KeB7KCRIOyeheugpe2VmOyEuOya"
    b64 .= "lC5gbiIrJHNlbGVjdGVkLnVybAogICAgICAgICAgICBTdGFydC1Qcm9jZXNzIC1GaWxlUGF0aCAkc2VsZWN0ZWQucGF0aCAtQXJndW1lbnRMaXN0ICRzZWxl"
    b64 .= "Y3RlZC51cmwgLVdpbmRvd1N0eWxlIE5vcm1hbAogICAgICAgICAgICBTdGFydC1TbGVlcCAtTWlsbGlzZWNvbmRzIDE4MDAKICAgICAgICAgICAgdHJ5IHsK"
    b64 .= "ICAgICAgICAgICAgICAgIFtXaW5kb3dzLkZvcm1zLkNsaXBib2FyZF06OlNldFRleHQoJHNlbGVjdGVkLnVybCkKICAgICAgICAgICAgICAgIFtXaW5kb3dz"
    b64 .= "LkZvcm1zLlNlbmRLZXlzXTo6U2VuZFdhaXQoJ15sJykKICAgICAgICAgICAgICAgIFN0YXJ0LVNsZWVwIC1NaWxsaXNlY29uZHMgMTIwCiAgICAgICAgICAg"
    b64 .= "ICAgICBbV2luZG93cy5Gb3Jtcy5TZW5kS2V5c106OlNlbmRXYWl0KCdedntFTlRFUn0nKQogICAgICAgICAgICAgICAgU3RhcnQtU2xlZXAgLU1pbGxpc2Vj"
    b64 .= "b25kcyAyNTAKICAgICAgICAgICAgICAgIFtXaW5kb3dzLkZvcm1zLkNsaXBib2FyZF06OlNldFRleHQoJGZvbGRlcikKICAgICAgICAgICAgfSBjYXRjaCB7"
    b64 .= "fQogICAgICAgICAgICBTdGFydC1Qcm9jZXNzIC1GaWxlUGF0aCAnZXhwbG9yZXIuZXhlJyAtQXJndW1lbnRMaXN0ICRmb2xkZXIKICAgICAgICB9IGNhdGNo"
    b64 .= "IHsKICAgICAgICAgICAgJG5vdGUuVGV4dD0n7ISk7LmYIOykgOu5hOulvCDsmYTro4ztlZjsp4Ag66q77ZaI7Iq164uI64ukLiDtjIzsnbwg67CPIOuEpO2K"
    b64 .= "uOybjO2BrOulvCDtmZXsnbjtlZjshLjsmpQuJwogICAgICAgICAgICBbdm9pZF1bV2luZG93cy5Gb3Jtcy5NZXNzYWdlQm94XTo6U2hvdygkZm9ybSwkXy5F"
    b64 .= "eGNlcHRpb24uTWVzc2FnZSwn7I+ZIOyXsOqysCDqtIDrpqwnKQogICAgICAgIH0gZmluYWxseSB7JGZvcm0uVXNlV2FpdEN1cnNvcj0kZmFsc2V9CiAgICB9"
    b64 .= "KQp9CmlmKCRDaGVja09ubHkpewogICAgVXBkYXRlLVJlZ2lzdHJhdGlvbgogICAgaWYoJGZvcm0uQ29udHJvbHMuQ291bnQgLW5lIDE1KXt0aHJvdyAiVW5l"
    b64 .= "eHBlY3RlZCBjb250cm9sIGNvdW50OiAkKCRmb3JtLkNvbnRyb2xzLkNvdW50KSJ9CiAgICBXcml0ZS1PdXRwdXQgJ01hbmFnZXIgZm9ybSBQQVNTJwp9IGVs"
    b64 .= "c2UgewogICAgW3ZvaWRdJGZvcm0uU2hvd0RpYWxvZygpCn0KJGZvcm0uRGlzcG9zZSgpCg0K"
    xml := ComObjCreate("MSXML2.DOMDocument.6.0")
    node := xml.createElement("b64")
    node.dataType := "bin.base64"
    node.text := b64
    stream := ComObjCreate("ADODB.Stream")
    stream.Type := 1
    stream.Open()
    stream.Write(node.nodeTypedValue)
    stream.Position := 0
    stream.Type := 2
    stream.Charset := "utf-8"
    psText := stream.ReadText()
    stream.Close()
    safeScriptDir := StrReplace(A_ScriptDir, "'", "''")
    psText := StrReplace(psText, "$PSScriptRoot", "'" . safeScriptDir . "'")
    tempPs1 := A_Temp . "\ssok_browser_mgr_" . A_TickCount . ".ps1"
    outStream := ComObjCreate("ADODB.Stream")
    outStream.Type := 2
    outStream.Charset := "utf-8"
    outStream.Open()
    outStream.WriteText(psText)
    outStream.SaveToFile(tempPs1, 2)
    outStream.Close()
    Run, powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File "%tempPs1%",, Hide UseErrorLevel
    if ErrorLevel
        MsgBox, 48, 쏙, 에듀파인 연결 관리를 시작할 수 없습니다.
return
SSOK_WorkTools_Update:
    ; 설치 폴더 밖의 임시 배치에서 실행해야 실행 파일도 교체할 수 있습니다.
    SSOK_UpdateSource := A_ScriptDir . "\쏙웹실행하기.bat"
    SSOK_UpdateBatch := A_Temp . "\SSOK4EDU_Update_" . DllCall("GetCurrentProcessId") . "_" . A_TickCount . ".bat"
    if FileExist(SSOK_UpdateSource)
    {
        FileCopy, %SSOK_UpdateSource%, %SSOK_UpdateBatch%, 1
        SSOK_UpdateFailed := ErrorLevel
    }
    else
    {
        UrlDownloadToFile, https://raw.githubusercontent.com/imyungho-sjeai/ssok4edu/main/쏙웹실행하기.bat, %SSOK_UpdateBatch%
        SSOK_UpdateFailed := ErrorLevel
    }
    if (SSOK_UpdateFailed || !FileExist(SSOK_UpdateBatch))
    {
        MsgBox, 16, 쏙 업데이트, 업데이트 실행 파일을 준비하지 못했습니다.`n인터넷 연결과 GitHub 다운로드를 확인해 주세요.
        return
    }
    SSOK_UpdateCommand := ComSpec . " /c " . Chr(34) . Chr(34) . SSOK_UpdateBatch . Chr(34) . " " . DllCall("GetCurrentProcessId") . Chr(34)
    Run, %SSOK_UpdateCommand%, %A_Temp%, UseErrorLevel
    if ErrorLevel
    {
        MsgBox, 16, 쏙 업데이트, 업데이트 프로그램을 실행하지 못했습니다.
        return
    }
    ExitApp
return
SSOK_WorkTools_BetaToggle:
    ; 현재 업무용 도구 창의 위치/크기를 기억한 뒤 숨기고,
    ; 그 자리에 Beta 창을 표시합니다.
    global SSOK_WorkToolsHwnd
    global SSOK_BetaReplaceX, SSOK_BetaReplaceY, SSOK_BetaReplaceW, SSOK_BetaReplaceH

    SSOK_BetaReplaceX := ""
    SSOK_BetaReplaceY := ""
    SSOK_BetaReplaceW := ""
    SSOK_BetaReplaceH := ""

    if (SSOK_WorkToolsHwnd != "")
    {
        WinGetPos, SSOK_BetaReplaceX, SSOK_BetaReplaceY, SSOK_BetaReplaceW, SSOK_BetaReplaceH, ahk_id %SSOK_WorkToolsHwnd%
        Gui, SSOKWorkTools:Hide
    }

    SSOK_ToolDynamicLabel := "SSOK_Expense_Tools_Open"
    if IsLabel(SSOK_ToolDynamicLabel)
        Gosub, %SSOK_ToolDynamicLabel%
return

SSOK_WorkTools_Travel:
    SSOK_ToolDynamicLabel := "SSOK_TrayOpenTravel"
    if IsLabel(SSOK_ToolDynamicLabel)
        Gosub, %SSOK_ToolDynamicLabel%
return

SSOK_WorkTools_Calc:
    Gosub, SSOK_Sidebar_Calc
return

SSOK_WorkTools_AutoClick:
    Gosub, SSOK_Advanced_AutoClick
return

SSOK_WorkTools_Timer:
    Gosub, SSOK_WorkTimer_Show
return

SSOK_WorkTools_CompanyInfo:
    SSOK_CompanyInfo_Show()
return

SSOK_WorkTools_Privacy:
    Gosub, SSOK_Advanced_Privacy
return

SSOK_WorkTools_CommaToggle:
    Gosub, SSOK_Advanced_CommaToggle
return

SSOK_WorkTools_MoneyToggle:
    Gosub, SSOK_Advanced_MoneyToggle
return

SSOK_WorkTools_CardCompare:
    SSOK_ToolDynamicLabel := "SSOK_Expense_Tools_CardCompare"
    if IsLabel(SSOK_ToolDynamicLabel)
        Gosub, %SSOK_ToolDynamicLabel%
return

SSOK_WorkTools_WorkPublic:
    SSOK_ToolDynamicLabel := "SSOK_Expense_Tools_WorkPublic"
    if IsLabel(SSOK_ToolDynamicLabel)
        Gosub, %SSOK_ToolDynamicLabel%
return

SSOK_WorkTools_SchoolSearch:
    Gosub, SSOK_Advanced_SchoolSearch
return

SSOK_WorkTools_SchoolSearchNational:
    Gosub, SSOK_Advanced_SaveMovedPos
    SSOK_ToolDynamicLabel := "SSOK_Sidebar_PrepareAction"
    if IsLabel(SSOK_ToolDynamicLabel)
        Gosub, %SSOK_ToolDynamicLabel%
    Gosub, SSOK_SchoolSearch_ShowNational
return

SSOK_WorkTools_LocalFinanceInfo:
    Gosub, SSOK_Advanced_SaveMovedPos
    SSOK_ToolDynamicLabel := "SSOK_Sidebar_PrepareAction"
    if IsLabel(SSOK_ToolDynamicLabel)
        Gosub, %SSOK_ToolDynamicLabel%
    SSOK_OpenLocalFinanceInfoForSejongElementary()
return

SSOK_WorkTools_ContractG2B:
    ; 업무용 도구의 현재 위치/크기를 저장하고 같은 자리에 교육청 선택창 표시
    SSOK_BetaReplaceX := ""
    SSOK_BetaReplaceY := ""
    SSOK_BetaReplaceW := ""
    SSOK_BetaReplaceH := ""

    if (SSOK_WorkToolsHwnd != "" && WinExist("ahk_id " . SSOK_WorkToolsHwnd))
    {
        WinGetPos, SSOK_BetaReplaceX, SSOK_BetaReplaceY, SSOK_BetaReplaceW, SSOK_BetaReplaceH, ahk_id %SSOK_WorkToolsHwnd%
        Gui, SSOKWorkTools:Hide
    }

    if IsFunc("SSOK_Expense_G2B_Show")
    {
        SSOK_G2B_ShowFunc := Func("SSOK_Expense_G2B_Show")
        SSOK_G2B_ShowFunc.Call()
    }
    else
        MsgBox, 48, SSOK 안내, 나라장터 교육청 선택 기능을 불러오지 못했습니다.
return

SSOK_WorkTools_ContractLofin365:
    Gosub, SSOK_Advanced_SaveMovedPos
    SSOK_ToolDynamicLabel := "SSOK_Sidebar_PrepareAction"
    if IsLabel(SSOK_ToolDynamicLabel)
        Gosub, %SSOK_ToolDynamicLabel%
    SSOK_Tool_OpenUrlPreferred("https://www.lofin365.go.kr/portal/LF3120302.do")
return

SSOK_WorkTools_ContractSejong:
    Gosub, SSOK_Advanced_SaveMovedPos
    SSOK_ToolDynamicLabel := "SSOK_Sidebar_PrepareAction"
    if IsLabel(SSOK_ToolDynamicLabel)
        Gosub, %SSOK_ToolDynamicLabel%
    SSOK_Tool_OpenUrlPreferred("https://www.sje.go.kr/sje/ir/selectCntrInfoList.do?mi=52495")
return

SSOKWorkToolsGuiEscape:
SSOKWorkToolsGuiClose:
    Gui, SSOKWorkTools:Destroy
    SSOK_WorkToolsHwnd := ""
return

SSOK_Sidebar_Advanced:
    Gosub, SSOK_Advanced_SaveMovedPos
    Gui, SSOKAdvanced:Destroy
    Gui, SSOKAdvanced:+AlwaysOnTop +ToolWindow +HwndSSOK_AdvancedHwnd
    Gui, SSOKAdvanced:Color, F7FBFF
    Gui, SSOKAdvanced:Font, s8 bold, Malgun Gothic
    Gui, SSOKAdvanced:Add, Button, x8 y8 w166 h25 gSSOK_Advanced_Win1, 간편 원인행위(win+2)
    Gui, SSOKAdvanced:Add, Button, x8 y39 w166 h25 gSSOK_Advanced_Win2, 간편 원인행위(win+4)
    Gui, SSOKAdvanced:Add, Button, x8 y70 w166 h25 gSSOK_Advanced_ExpenseDraft, 간편 지출품의(win+1)
    SSOK_AdvancedW := 182
    SSOK_AdvancedH := 107
    if (SSOK_AdvancedCustomPos = 1 && SSOK_AdvancedSavedX != "" && SSOK_AdvancedSavedY != "")
    {
        SSOK_AdvancedX := SSOK_AdvancedSavedX
        SSOK_AdvancedY := SSOK_AdvancedSavedY
    }
    else
    {
        if (SSOK_SidebarHwnd != "")
            WinGetPos, SSOK_AdvancedX, SSOK_AdvancedSideY,,, ahk_id %SSOK_SidebarHwnd%
        else
        {
            SSOK_AdvancedX := SSOK_SidebarX
            SSOK_AdvancedSideY := SSOK_SidebarY
        }
        SSOK_AdvancedY := SSOK_AdvancedSideY + SSOK_SidebarH - SSOK_AdvancedH - 22
    }
    SysGet, SSOK_AdvancedWork, MonitorWorkArea
    if (SSOK_AdvancedX < SSOK_AdvancedWorkLeft)
        SSOK_AdvancedX := SSOK_AdvancedWorkLeft
    if (SSOK_AdvancedX > SSOK_AdvancedWorkRight - SSOK_AdvancedW)
        SSOK_AdvancedX := SSOK_AdvancedWorkRight - SSOK_AdvancedW
    if (SSOK_AdvancedY < SSOK_AdvancedWorkTop)
        SSOK_AdvancedY := SSOK_AdvancedWorkTop
    if (SSOK_AdvancedY > SSOK_AdvancedWorkBottom - SSOK_AdvancedH)
        SSOK_AdvancedY := SSOK_AdvancedWorkBottom - SSOK_AdvancedH
    Gui, SSOKAdvanced:Show, x%SSOK_AdvancedX% y%SSOK_AdvancedY% w%SSOK_AdvancedW% h%SSOK_AdvancedH%, Hidden Menu
    WinSet, AlwaysOnTop, On, ahk_id %SSOK_AdvancedHwnd%
    WinActivate, ahk_id %SSOK_AdvancedHwnd%
    SetTimer, SSOK_Advanced_TrackMovedPos, 700
return

SSOK_Advanced_Privacy:
    SSOK_ToolDynamicLabel := "SSOK_Sidebar_PrepareAction"
    if IsLabel(SSOK_ToolDynamicLabel)
        Gosub, %SSOK_ToolDynamicLabel%
    Gosub, SSOK_DoPrivacyMask
return

SSOK_Advanced_Win1:
    Gosub, SSOK_Advanced_SaveMovedPos
    SSOK_ToolDynamicLabel := "SSOK_Sidebar_PrepareAction"
    if IsLabel(SSOK_ToolDynamicLabel)
        Gosub, %SSOK_ToolDynamicLabel%
    SSOK_ToolDynamicLabel := "SSOK_Expense_DoWin1_KEdufine_TabSeq_10_1_4"
    if IsLabel(SSOK_ToolDynamicLabel)
        Gosub, %SSOK_ToolDynamicLabel%
return

SSOK_Advanced_Win2:
    Gosub, SSOK_Advanced_SaveMovedPos
    SSOK_ToolDynamicLabel := "SSOK_Sidebar_PrepareAction"
    if IsLabel(SSOK_ToolDynamicLabel)
        Gosub, %SSOK_ToolDynamicLabel%
    SSOK_ToolDynamicLabel := "SSOK_Expense_DoWin4_KEdufine_TabSeq"
    if IsLabel(SSOK_ToolDynamicLabel)
        Gosub, %SSOK_ToolDynamicLabel%
return

SSOK_Advanced_ExpenseDraft:
    SSOK_ToolDynamicLabel := "SSOK_Sidebar_PrepareAction"
    if IsLabel(SSOK_ToolDynamicLabel)
        Gosub, %SSOK_ToolDynamicLabel%
    ; 단독 실행에서는 expense 모듈이 없으므로 존재할 때만 호출
    if IsFunc("SSOK_Expense_Run")
        Func("SSOK_Expense_Run").Call()
return

SSOK_Advanced_CommaToggle:
    Gosub, SSOK_Advanced_SaveMovedPos
    SSOK_ToolDynamicLabel := "SSOK_Sidebar_PrepareAction"
    if IsLabel(SSOK_ToolDynamicLabel)
        Gosub, %SSOK_ToolDynamicLabel%
    SSOK_ToolDynamicLabel := "SSOK_DoCommaToggle"
    if IsLabel(SSOK_ToolDynamicLabel)
        Gosub, %SSOK_ToolDynamicLabel%
return

SSOK_Advanced_MoneyToggle:
    Gosub, SSOK_Advanced_SaveMovedPos
    SSOK_ToolDynamicLabel := "SSOK_Sidebar_PrepareAction"
    if IsLabel(SSOK_ToolDynamicLabel)
        Gosub, %SSOK_ToolDynamicLabel%
    ; Win+F2와 동일한 기존 금액 한글화/토글 로직 사용
    SSOK_ToolDynamicLabel := "SSOK_DoF2"
    if IsLabel(SSOK_ToolDynamicLabel)
        Gosub, %SSOK_ToolDynamicLabel%
return

SSOK_Advanced_AutoClick:
    Gosub, SSOK_Advanced_SaveMovedPos
    Gosub, SSOK_AutoClick_Show
return

SSOK_WorkTimer_Show:
    if (SSOK_WorkTimerHwnd && WinExist("ahk_id " . SSOK_WorkTimerHwnd))
    {
        Gui, SSOKWorkTimer:Show
        WinActivate, ahk_id %SSOK_WorkTimerHwnd%
        return
    }

    SSOK_WorkTimerRunning := 0
    SSOK_WorkTimerPaused := 0
    SSOK_WorkTimerInitialSec := 180
    SSOK_WorkTimerRemainingSec := 180
    SSOK_WorkTimerStartTick := 0
    SSOK_WorkTimerDurationMs := 0
    SSOK_WorkTimerAlarmActive := 0

    Gui, SSOKWorkTimer:Destroy
    Gui, SSOKWorkTimer:+AlwaysOnTop +ToolWindow +HwndSSOK_WorkTimerHwnd
    Gui, SSOKWorkTimer:Color, F7FBFF

    Gui, SSOKWorkTimer:Font, s11 bold, Malgun Gothic
    Gui, SSOKWorkTimer:Add, Text, x0 y10 w540 h26 Center c005BAC, 교육행정 업무용 타이머

    Gui, SSOKWorkTimer:Font, s9 norm, Malgun Gothic
    Gui, SSOKWorkTimer:Add, GroupBox, x12 y42 w516 h58, Presets
    Gui, SSOKWorkTimer:Add, Radio, x24  y64 w58 h22 Group vSSOK_WorkTimerPreset gSSOK_WorkTimer_Preset Checked, 3분
    Gui, SSOKWorkTimer:Add, Radio, x84  y64 w58 h22 gSSOK_WorkTimer_Preset, 5분
    Gui, SSOKWorkTimer:Add, Radio, x144 y64 w58 h22 gSSOK_WorkTimer_Preset, 10분
    Gui, SSOKWorkTimer:Add, Radio, x204 y64 w58 h22 gSSOK_WorkTimer_Preset, 15분
    Gui, SSOKWorkTimer:Add, Radio, x264 y64 w58 h22 gSSOK_WorkTimer_Preset, 30분
    Gui, SSOKWorkTimer:Add, Radio, x324 y64 w58 h22 gSSOK_WorkTimer_Preset, 45분
    Gui, SSOKWorkTimer:Add, Radio, x384 y64 w58 h22 gSSOK_WorkTimer_Preset, 50분
    Gui, SSOKWorkTimer:Add, Radio, x444 y64 w58 h22 gSSOK_WorkTimer_Preset, 60분

    Gui, SSOKWorkTimer:Add, GroupBox, x12 y108 w350 h84, 직접 설정
    Gui, SSOKWorkTimer:Add, Text, x34 y128 w72 h20 Center, 시
    Gui, SSOKWorkTimer:Add, Text, x142 y128 w72 h20 Center, 분
    Gui, SSOKWorkTimer:Add, Text, x250 y128 w72 h20 Center, 초
    Gui, SSOKWorkTimer:Add, Edit, x34 y150 w72 h24 Center Number Limit2 vSSOK_WorkTimerHours gSSOK_WorkTimer_EditChanged, 0
    Gui, SSOKWorkTimer:Add, UpDown, Range0-99, 0
    Gui, SSOKWorkTimer:Add, Edit, x142 y150 w72 h24 Center Number Limit2 vSSOK_WorkTimerMinutes gSSOK_WorkTimer_EditChanged, 3
    Gui, SSOKWorkTimer:Add, UpDown, Range0-59, 3
    Gui, SSOKWorkTimer:Add, Edit, x250 y150 w72 h24 Center Number Limit2 vSSOK_WorkTimerSeconds gSSOK_WorkTimer_EditChanged, 0
    Gui, SSOKWorkTimer:Add, UpDown, Range0-59, 0

    Gui, SSOKWorkTimer:Add, Button, x382 y120 w126 h30 vSSOK_WorkTimerStartStop gSSOK_WorkTimer_StartStop, 시작
    Gui, SSOKWorkTimer:Add, Button, x382 y158 w126 h30 gSSOK_WorkTimer_Reset, 초기화

    Gui, SSOKWorkTimer:Font, s30 bold, Malgun Gothic
    Gui, SSOKWorkTimer:Add, Text, x20 y202 w500 h52 Center vSSOK_WorkTimerDisplay, 00:03:00
    Gui, SSOKWorkTimer:Font, s9 norm, Malgun Gothic
    Gui, SSOKWorkTimer:Add, Progress, x20 y258 w500 h24 Range0-100 c00B050 BackgroundE6E6E6 vSSOK_WorkTimerProgress, 100

    Gui, SSOKWorkTimer:Add, CheckBox, x302 y292 w105 h22 vSSOK_WorkTimerAutoRestart, 자동 재시작
    Gui, SSOKWorkTimer:Add, CheckBox, x416 y292 w104 h22 vSSOK_WorkTimerRingForever, 알림 계속
    Gui, SSOKWorkTimer:Add, Text, x20 y294 w260 h20 c666666 vSSOK_WorkTimerStatus, 대기 중

    SSOK_Tool_GetSidebarAttachedGuiPos(540, 324, SSOK_WorkTimerWinX, SSOK_WorkTimerWinY)
    Gui, SSOKWorkTimer:Show, x%SSOK_WorkTimerWinX% y%SSOK_WorkTimerWinY% w540 h324, 교육행정 업무용 타이머
return

SSOK_WorkTimer_Preset:
    if (SSOK_WorkTimerRunning)
    {
        SetTimer, SSOK_WorkTimer_Tick, Off
        SSOK_WorkTimerRunning := 0
    }
    Gosub, SSOK_WorkTimer_StopAlarm
    SSOK_WorkTimerPaused := 0
    Gui, SSOKWorkTimer:Submit, NoHide

    if (SSOK_WorkTimerPreset = 1)
        SSOK_WorkTimerPresetMin := 3
    else if (SSOK_WorkTimerPreset = 2)
        SSOK_WorkTimerPresetMin := 5
    else if (SSOK_WorkTimerPreset = 3)
        SSOK_WorkTimerPresetMin := 10
    else if (SSOK_WorkTimerPreset = 4)
        SSOK_WorkTimerPresetMin := 15
    else if (SSOK_WorkTimerPreset = 5)
        SSOK_WorkTimerPresetMin := 30
    else if (SSOK_WorkTimerPreset = 6)
        SSOK_WorkTimerPresetMin := 45
    else if (SSOK_WorkTimerPreset = 7)
        SSOK_WorkTimerPresetMin := 50
    else
        SSOK_WorkTimerPresetMin := 60

    SSOK_WorkTimerPresetH := Floor(SSOK_WorkTimerPresetMin / 60)
    SSOK_WorkTimerPresetM := Mod(SSOK_WorkTimerPresetMin, 60)
    GuiControl, SSOKWorkTimer:, SSOK_WorkTimerHours, %SSOK_WorkTimerPresetH%
    GuiControl, SSOKWorkTimer:, SSOK_WorkTimerMinutes, %SSOK_WorkTimerPresetM%
    GuiControl, SSOKWorkTimer:, SSOK_WorkTimerSeconds, 0
    GuiControl, SSOKWorkTimer:, SSOK_WorkTimerStartStop, 시작
    GuiControl, SSOKWorkTimer:, SSOK_WorkTimerStatus, 대기 중
    SSOK_WorkTimerInitialSec := SSOK_WorkTimerPresetMin * 60
    SSOK_WorkTimerRemainingSec := SSOK_WorkTimerInitialSec
    Gosub, SSOK_WorkTimer_UpdateDisplay
return

SSOK_WorkTimer_EditChanged:
    if (SSOK_WorkTimerRunning)
    {
        SetTimer, SSOK_WorkTimer_Tick, Off
        SSOK_WorkTimerRunning := 0
        Gosub, SSOK_WorkTimer_StopAlarm
        GuiControl, SSOKWorkTimer:, SSOK_WorkTimerStartStop, 시작
    }

    SSOK_WorkTimerPaused := 0
    Gui, SSOKWorkTimer:Submit, NoHide
    SSOK_WorkTimerH := SSOK_WorkTimerHours + 0
    SSOK_WorkTimerM := SSOK_WorkTimerMinutes + 0
    SSOK_WorkTimerS := SSOK_WorkTimerSeconds + 0
    if (SSOK_WorkTimerH < 0)
        SSOK_WorkTimerH := 0
    if (SSOK_WorkTimerM < 0)
        SSOK_WorkTimerM := 0
    if (SSOK_WorkTimerM > 59)
        SSOK_WorkTimerM := 59
    if (SSOK_WorkTimerS < 0)
        SSOK_WorkTimerS := 0
    if (SSOK_WorkTimerS > 59)
        SSOK_WorkTimerS := 59

    SSOK_WorkTimerInitialSec := (SSOK_WorkTimerH * 3600) + (SSOK_WorkTimerM * 60) + SSOK_WorkTimerS
    SSOK_WorkTimerRemainingSec := SSOK_WorkTimerInitialSec
    GuiControl, SSOKWorkTimer:, SSOK_WorkTimerStatus, 대기 중
    Gosub, SSOK_WorkTimer_UpdateDisplay
return

SSOK_WorkTimer_StartStop:
    if (SSOK_WorkTimerAlarmActive && !SSOK_WorkTimerRunning)
    {
        Gosub, SSOK_WorkTimer_StopAlarm
        GuiControl, SSOKWorkTimer:, SSOK_WorkTimerStartStop, 시작
        GuiControl, SSOKWorkTimer:, SSOK_WorkTimerStatus, 알림 중지
        return
    }

    if (SSOK_WorkTimerRunning)
    {
        Gosub, SSOK_WorkTimer_Pause
        return
    }

    Gosub, SSOK_WorkTimer_StopAlarm

    if (!SSOK_WorkTimerPaused)
    {
        Gui, SSOKWorkTimer:Submit, NoHide
        SSOK_WorkTimerH := SSOK_WorkTimerHours + 0
        SSOK_WorkTimerM := SSOK_WorkTimerMinutes + 0
        SSOK_WorkTimerS := SSOK_WorkTimerSeconds + 0

        if (SSOK_WorkTimerM > 59 || SSOK_WorkTimerS > 59)
        {
            MsgBox, 48, 교육행정 업무용 타이머, 분과 초는 0~59 범위로 입력해 주세요.
            return
        }

        SSOK_WorkTimerInitialSec := (SSOK_WorkTimerH * 3600) + (SSOK_WorkTimerM * 60) + SSOK_WorkTimerS
        SSOK_WorkTimerRemainingSec := SSOK_WorkTimerInitialSec
    }

    if (SSOK_WorkTimerRemainingSec <= 0)
    {
        MsgBox, 48, 교육행정 업무용 타이머, 시간을 1초 이상 설정해 주세요.
        return
    }

    if (SSOK_WorkTimerInitialSec <= 0)
        SSOK_WorkTimerInitialSec := SSOK_WorkTimerRemainingSec

    SSOK_WorkTimerDurationMs := SSOK_WorkTimerRemainingSec * 1000
    SSOK_WorkTimerStartTick := A_TickCount
    SSOK_WorkTimerRunning := 1
    SSOK_WorkTimerPaused := 0
    GuiControl, SSOKWorkTimer:, SSOK_WorkTimerStartStop, 중지
    GuiControl, SSOKWorkTimer:, SSOK_WorkTimerStatus, 실행 중
    SetTimer, SSOK_WorkTimer_Tick, 200
    Gosub, SSOK_WorkTimer_UpdateDisplay
return

SSOK_WorkTimer_Pause:
    if (!SSOK_WorkTimerRunning)
        return

    SSOK_WorkTimerElapsedMs := A_TickCount - SSOK_WorkTimerStartTick
    if (SSOK_WorkTimerElapsedMs < 0)
        SSOK_WorkTimerElapsedMs += 4294967296
    SSOK_WorkTimerRemainMs := SSOK_WorkTimerDurationMs - SSOK_WorkTimerElapsedMs
    if (SSOK_WorkTimerRemainMs < 0)
        SSOK_WorkTimerRemainMs := 0

    SSOK_WorkTimerRemainingSec := Ceil(SSOK_WorkTimerRemainMs / 1000)
    SSOK_WorkTimerRunning := 0
    SSOK_WorkTimerPaused := 1
    SetTimer, SSOK_WorkTimer_Tick, Off
    Gosub, SSOK_WorkTimer_StopAlarm
    GuiControl, SSOKWorkTimer:, SSOK_WorkTimerStartStop, 시작
    GuiControl, SSOKWorkTimer:, SSOK_WorkTimerStatus, 일시 정지
    Gosub, SSOK_WorkTimer_UpdateDisplay
return

SSOK_WorkTimer_Reset:
    SetTimer, SSOK_WorkTimer_Tick, Off
    SSOK_WorkTimerRunning := 0
    SSOK_WorkTimerPaused := 0
    Gosub, SSOK_WorkTimer_StopAlarm
    Gui, SSOKWorkTimer:Submit, NoHide

    SSOK_WorkTimerH := SSOK_WorkTimerHours + 0
    SSOK_WorkTimerM := SSOK_WorkTimerMinutes + 0
    SSOK_WorkTimerS := SSOK_WorkTimerSeconds + 0
    if (SSOK_WorkTimerM > 59)
        SSOK_WorkTimerM := 59
    if (SSOK_WorkTimerS > 59)
        SSOK_WorkTimerS := 59
    SSOK_WorkTimerInitialSec := (SSOK_WorkTimerH * 3600) + (SSOK_WorkTimerM * 60) + SSOK_WorkTimerS
    SSOK_WorkTimerRemainingSec := SSOK_WorkTimerInitialSec
    GuiControl, SSOKWorkTimer:, SSOK_WorkTimerStartStop, 시작
    GuiControl, SSOKWorkTimer:, SSOK_WorkTimerStatus, 대기 중
    Gosub, SSOK_WorkTimer_UpdateDisplay
return

SSOK_WorkTimer_Tick:
    if (!SSOK_WorkTimerRunning)
        return

    SSOK_WorkTimerElapsedMs := A_TickCount - SSOK_WorkTimerStartTick
    if (SSOK_WorkTimerElapsedMs < 0)
        SSOK_WorkTimerElapsedMs += 4294967296
    SSOK_WorkTimerRemainMs := SSOK_WorkTimerDurationMs - SSOK_WorkTimerElapsedMs

    if (SSOK_WorkTimerRemainMs <= 0)
    {
        SSOK_WorkTimerRemainingSec := 0
        Gosub, SSOK_WorkTimer_UpdateDisplay
        Gui, SSOKWorkTimer:Submit, NoHide

        if (SSOK_WorkTimerRingForever)
        {
            SSOK_WorkTimerAlarmActive := 1
            SetTimer, SSOK_WorkTimer_Ring, 850
            Gosub, SSOK_WorkTimer_Ring
        }
        else
        {
            SoundBeep, 1200, 180
            SoundBeep, 1600, 180
            SoundBeep, 1200, 180
        }

        if (SSOK_WorkTimerAutoRestart && SSOK_WorkTimerInitialSec > 0)
        {
            SSOK_WorkTimerRemainingSec := SSOK_WorkTimerInitialSec
            SSOK_WorkTimerDurationMs := SSOK_WorkTimerInitialSec * 1000
            SSOK_WorkTimerStartTick := A_TickCount
            SSOK_WorkTimerRunning := 1
            SSOK_WorkTimerPaused := 0
            GuiControl, SSOKWorkTimer:, SSOK_WorkTimerStartStop, 중지
            GuiControl, SSOKWorkTimer:, SSOK_WorkTimerStatus, 자동 재시작
            Gosub, SSOK_WorkTimer_UpdateDisplay
            return
        }

        SSOK_WorkTimerRunning := 0
        SSOK_WorkTimerPaused := 0
        SetTimer, SSOK_WorkTimer_Tick, Off
        if (SSOK_WorkTimerAlarmActive)
        {
            GuiControl, SSOKWorkTimer:, SSOK_WorkTimerStartStop, 중지
            GuiControl, SSOKWorkTimer:, SSOK_WorkTimerStatus, 시간 종료 - 알림 중
        }
        else
        {
            GuiControl, SSOKWorkTimer:, SSOK_WorkTimerStartStop, 시작
            GuiControl, SSOKWorkTimer:, SSOK_WorkTimerStatus, 시간 종료
        }
        return
    }

    SSOK_WorkTimerRemainingSec := Ceil(SSOK_WorkTimerRemainMs / 1000)
    Gosub, SSOK_WorkTimer_UpdateDisplay
return

SSOK_WorkTimer_Ring:
    if (!SSOK_WorkTimerAlarmActive)
    {
        SetTimer, SSOK_WorkTimer_Ring, Off
        return
    }
    SoundBeep, 1450, 180
return

SSOK_WorkTimer_StopAlarm:
    SSOK_WorkTimerAlarmActive := 0
    SetTimer, SSOK_WorkTimer_Ring, Off
return

SSOK_WorkTimer_UpdateDisplay:
    SSOK_WorkTimerDisplayText := SSOK_WorkTimer_FormatTime(SSOK_WorkTimerRemainingSec)
    GuiControl, SSOKWorkTimer:, SSOK_WorkTimerDisplay, %SSOK_WorkTimerDisplayText%

    if (SSOK_WorkTimerInitialSec > 0)
        SSOK_WorkTimerPercent := Floor((SSOK_WorkTimerRemainingSec * 100) / SSOK_WorkTimerInitialSec)
    else
        SSOK_WorkTimerPercent := 0

    if (SSOK_WorkTimerPercent < 0)
        SSOK_WorkTimerPercent := 0
    if (SSOK_WorkTimerPercent > 100)
        SSOK_WorkTimerPercent := 100
    GuiControl, SSOKWorkTimer:, SSOK_WorkTimerProgress, %SSOK_WorkTimerPercent%
return

SSOKWorkTimerGuiClose:
SSOKWorkTimerGuiEscape:
    Gui, SSOKWorkTimer:Hide
return

SSOK_WorkTimer_FormatTime(totalSec)
{
    totalSec := Floor(totalSec + 0)
    if (totalSec < 0)
        totalSec := 0
    hours := Floor(totalSec / 3600)
    minutes := Floor(Mod(totalSec, 3600) / 60)
    seconds := Mod(totalSec, 60)
    return SSOK_WorkTimer_Pad2(hours) . ":" . SSOK_WorkTimer_Pad2(minutes) . ":" . SSOK_WorkTimer_Pad2(seconds)
}

SSOK_WorkTimer_Pad2(value)
{
    value := Floor(value + 0)
    return (value < 10 ? "0" . value : value)
}

SSOK_Advanced_SchoolSearch:
    Gosub, SSOK_Advanced_SaveMovedPos
    SSOK_ToolDynamicLabel := "SSOK_Sidebar_PrepareAction"
    if IsLabel(SSOK_ToolDynamicLabel)
        Gosub, %SSOK_ToolDynamicLabel%
    SSOK_OpenSchoolInfo2ForSejongElementary()
return

SSOK_SchoolSearch_ShowNational:
    Gosub, SSOK_Advanced_SaveMovedPos
    SSOK_ToolDynamicLabel := "SSOK_Sidebar_PrepareAction"
    if IsLabel(SSOK_ToolDynamicLabel)
        Gosub, %SSOK_ToolDynamicLabel%
    Gosub, SSOK_SchoolSearch_Show
return

SSOK_Advanced_EduOfficeSearch:
    Gosub, SSOK_Advanced_SaveMovedPos
    SSOK_ToolDynamicLabel := "SSOK_Sidebar_PrepareAction"
    if IsLabel(SSOK_ToolDynamicLabel)
        Gosub, %SSOK_ToolDynamicLabel%
    Gosub, SSOK_EduOfficeSearch_Show
return

SSOK_AutoClick_Show:
    if (SSOK_AutoClickHwnd && WinExist("ahk_id " . SSOK_AutoClickHwnd))
    {
        Gui, SSOKAutoClick:Show
        return
    }
    Gosub, SSOK_AutoClick_Stop
    Gosub, SSOK_AutoClick_StopSchedule
    SSOK_AutoClickIni := SSOK_IniFile
    IniRead, SSOK_AutoClickSec, %SSOK_AutoClickIni%, AutoClick, Sec, 0
    SSOK_AutoClickDefaultEnabled := (SSOK_AutoClickSec > 0 ? 1 : 0)
    SSOK_AutoClickDefaultValue := (SSOK_AutoClickSec > 0 ? SSOK_AutoClickSec : 5)
    IniRead, SSOK_AutoClickEnabled, %SSOK_AutoClickIni%, AutoClick, IntervalEnabled, %SSOK_AutoClickDefaultEnabled%
    IniRead, SSOK_AutoClickIntervalValue, %SSOK_AutoClickIni%, AutoClick, IntervalValue, %SSOK_AutoClickDefaultValue%
    IniRead, SSOK_AutoClickIntervalUnit, %SSOK_AutoClickIni%, AutoClick, IntervalUnit, 1
    SSOK_AutoClickEnabled := (SSOK_AutoClickEnabled = 1 ? 1 : 0)
    if (SSOK_AutoClickIntervalUnit != 2 && SSOK_AutoClickIntervalUnit != 3)
        SSOK_AutoClickIntervalUnit := 1
    SSOK_AutoClickToday := SubStr(A_Now, 1, 8)
    IniRead, SSOK_AutoClickModeSaved, %SSOK_AutoClickIni%, AutoClick, Mode, 1
    IniRead, SSOK_AutoClickTimeModeSaved, %SSOK_AutoClickIni%, AutoClick, TimeMode, 1
    IniRead, SSOK_AutoClickIX, %SSOK_AutoClickIni%, AutoClick, IX, __SSOK_EMPTY__
    IniRead, SSOK_AutoClickIY, %SSOK_AutoClickIni%, AutoClick, IY, __SSOK_EMPTY__
    IniRead, SSOK_AutoClickCoordOneVer, %SSOK_AutoClickIni%, AutoClick, CoordOneVer, 0
    if (SSOK_AutoClickIX = "__SSOK_EMPTY__")
        SSOK_AutoClickIX := ""
    if (SSOK_AutoClickIY = "__SSOK_EMPTY__")
        SSOK_AutoClickIY := ""
    Loop, 5
    {
        idx := A_Index
        IniRead, SSOK_AutoClickUse%idx%, %SSOK_AutoClickIni%, AutoClick, Use%idx%, 0
        IniRead, SSOK_AutoClickX%idx%, %SSOK_AutoClickIni%, AutoClick, X%idx%, __SSOK_EMPTY__
        IniRead, SSOK_AutoClickY%idx%, %SSOK_AutoClickIni%, AutoClick, Y%idx%, __SSOK_EMPTY__
        IniRead, SSOK_AutoClickH%idx%, %SSOK_AutoClickIni%, AutoClick, H%idx%, 00
        IniRead, SSOK_AutoClickM%idx%, %SSOK_AutoClickIni%, AutoClick, M%idx%, 00
        IniRead, SSOK_AutoClickS%idx%, %SSOK_AutoClickIni%, AutoClick, S%idx%, 00
        IniRead, SSOK_AutoClickDate%idx%, %SSOK_AutoClickIni%, AutoClick, Date%idx%, %SSOK_AutoClickToday%
        IniRead, SSOK_AutoClickAmPm%idx%, %SSOK_AutoClickIni%, AutoClick, AmPm%idx%, __SSOK_EMPTY__
        if (SSOK_AutoClickAmPm%idx% = "__SSOK_EMPTY__")
        {
            ; Migrate the previous 24-hour schedule without changing its time of day.
            SSOK_AutoClickAmPm%idx% := (SSOK_AutoClickH%idx% >= 12 ? 2 : 1)
            SSOK_AutoClickH%idx% := Mod(SSOK_AutoClickH%idx%, 12)
            if (SSOK_AutoClickH%idx% = 0)
                SSOK_AutoClickH%idx% := 12
        }
        if (SSOK_AutoClickAmPm%idx% != 2)
            SSOK_AutoClickAmPm%idx% := 1
        if (!SSOK_AutoClickValidDate(SSOK_AutoClickDate%idx%))
            SSOK_AutoClickDate%idx% := SSOK_AutoClickToday
        IniRead, SSOK_AutoClickTextHex, %SSOK_AutoClickIni%, AutoClick, TextHex%idx%, __SSOK_EMPTY__
        SSOK_AutoClickText%idx% := SSOK_AutoClickDecodeText(SSOK_AutoClickTextHex)
        if (SSOK_AutoClickUse%idx% != 1)
            SSOK_AutoClickUse%idx% := 0
        if (SSOK_AutoClickX%idx% = "__SSOK_EMPTY__")
            SSOK_AutoClickX%idx% := ""
        if (SSOK_AutoClickY%idx% = "__SSOK_EMPTY__")
            SSOK_AutoClickY%idx% := ""
        SSOK_AutoClickH%idx% := SSOK_AutoClickPad2(SSOK_AutoClickH%idx%)
        SSOK_AutoClickM%idx% := SSOK_AutoClickPad2(SSOK_AutoClickM%idx%)
        SSOK_AutoClickS%idx% := SSOK_AutoClickPad2(SSOK_AutoClickS%idx%)
    }

    if (SSOK_AutoClickSec = "" || SSOK_AutoClickSec = "ERROR")
        SSOK_AutoClickSec := 0
    IniWrite, 2, %SSOK_AutoClickIni%, AutoClick, CoordOneVer
    if (SSOK_AutoClickModeSaved != 2)
        SSOK_AutoClickModeSaved := 1
    if (SSOK_AutoClickTimeModeSaved != 2)
        SSOK_AutoClickTimeModeSaved := 1
    SSOK_AutoClickCursorChecked := (SSOK_AutoClickModeSaved = 1 ? 1 : 0)
    SSOK_AutoClickCoordChecked := (SSOK_AutoClickModeSaved = 2 ? 1 : 0)
    SSOK_AutoClickTimeCursorChecked := (SSOK_AutoClickTimeModeSaved = 1 ? 1 : 0)
    SSOK_AutoClickTimeCoordChecked := (SSOK_AutoClickTimeModeSaved = 2 ? 1 : 0)

    Gui, SSOKAutoClick:Destroy
    Gui, SSOKAutoClick:+AlwaysOnTop +ToolWindow +HwndSSOK_AutoClickHwnd
    Gui, SSOKAutoClick:Color, F7FBFF
    Gui, SSOKAutoClick:Font, s11 bold, Malgun Gothic
    Gui, SSOKAutoClick:Add, Text, x0 y10 w980 h26 Center c005BAC, 자동 마우스 클릭
    Gui, SSOKAutoClick:Font, s9 norm, Malgun Gothic
    Gui, SSOKAutoClick:Add, GroupBox, x14 y42 w952 h186, 1. 간격 반복 클릭
    Gui, SSOKAutoClick:Add, CheckBox, x30 y70 w150 h24 vSSOK_AutoClickEnabled Checked%SSOK_AutoClickEnabled% gSSOK_AutoClick_ToggleInterval, 반복 클릭 사용
    Gui, SSOKAutoClick:Add, Text, x200 y70 w65 h24 +0x200, 반복 간격
    Gui, SSOKAutoClick:Add, Edit, x270 y70 w70 h24 Center vSSOK_AutoClickIntervalValue, %SSOK_AutoClickIntervalValue%
    Gui, SSOKAutoClick:Add, DropDownList, x350 y70 w68 vSSOK_AutoClickIntervalUnit AltSubmit Choose%SSOK_AutoClickIntervalUnit%, 초|분|시간
    Gui, SSOKAutoClick:Add, Text, x436 y70 w490 h24 +0x200 c555555, 마다 클릭 (예: 5초 / 1분 / 2시간, 최소 0.1초)
    Gui, SSOKAutoClick:Add, Radio, x30 y104 w280 h22 Group vSSOK_AutoClickMode hwndSSOK_AutoClickModeCursorHwnd Checked%SSOK_AutoClickCursorChecked%, 좌표 미지정 (현재 마우스 위치)
    Gui, SSOKAutoClick:Add, Radio, x30 y134 w90 h24 hwndSSOK_AutoClickModeCoordHwnd Checked%SSOK_AutoClickCoordChecked%, 좌표 지정
    Gui, SSOKAutoClick:Add, Text, x130 y134 w16 h24 +0x200, X
    Gui, SSOKAutoClick:Add, Edit, x150 y134 w70 h24 Center vSSOK_AutoClickIX, %SSOK_AutoClickIX%
    Gui, SSOKAutoClick:Add, Text, x232 y134 w16 h24 +0x200, Y
    Gui, SSOKAutoClick:Add, Edit, x252 y134 w70 h24 Center vSSOK_AutoClickIY, %SSOK_AutoClickIY%
    Gui, SSOKAutoClick:Add, Button, x340 y133 w82 h26 vSSOK_AutoClickIntervalFind gSSOK_AutoClick_FindInterval, 좌표찾기
    Gui, SSOKAutoClick:Add, Button, x30 y180 w90 h30 vSSOK_AutoClickIntervalStart gSSOK_AutoClick_Start, 시작
    Gui, SSOKAutoClick:Add, Button, x132 y180 w90 h30 gSSOK_AutoClick_Stop, 중지
    Gui, SSOKAutoClick:Add, Text, x240 y184 w480 h24 vSSOK_AutoClickIntervalStatus c005BAC, 대기 중

    Gui, SSOKAutoClick:Add, GroupBox, x14 y242 w952 h354, 2. 날짜 / 시간 예약 클릭 + 텍스트 입력
    Gui, SSOKAutoClick:Add, Radio, x30 y268 w280 h22 Group vSSOK_AutoClickTimeMode hwndSSOK_AutoClickTimeModeCursorHwnd Checked%SSOK_AutoClickTimeCursorChecked%, 좌표 미지정 (현재 마우스 위치)
    Gui, SSOKAutoClick:Add, Radio, x330 y268 w280 h22 hwndSSOK_AutoClickTimeModeCoordHwnd Checked%SSOK_AutoClickTimeCoordChecked%, 좌표 지정 (회차별 X / Y 사용)
    Gui, SSOKAutoClick:Add, Text, x30 y304 w45 h22, 사용
    Gui, SSOKAutoClick:Add, Text, x78 y304 w45 h22, 회차
    Gui, SSOKAutoClick:Add, Text, x130 y304 w126 h22 Center, 실행 날짜 (달력 선택)
    Gui, SSOKAutoClick:Add, Text, x264 y304 w194 h22 Center, 오전 / 오후  시 : 분 : 초
    Gui, SSOKAutoClick:Add, Text, x470 y304 w56 h22 Center, X
    Gui, SSOKAutoClick:Add, Text, x536 y304 w56 h22 Center, Y
    Gui, SSOKAutoClick:Add, Text, x688 y304 w260 h22, 입력할 텍스트 (선택)
    Loop, 5
    {
        idx := A_Index
        rowY := 332 + ((idx - 1) * 36)
        useChecked := SSOK_AutoClickUse%idx%
        chooseDate := SSOK_AutoClickDate%idx%
        chooseAmPm := SSOK_AutoClickAmPm%idx%
        Gui, SSOKAutoClick:Add, CheckBox, x40 y%rowY% w24 h24 vSSOK_AutoClickUse%idx% Checked%useChecked%
        Gui, SSOKAutoClick:Add, Text, x78 y%rowY% w48 h24 +0x200, %idx%회차
        Gui, SSOKAutoClick:Add, DateTime, x130 y%rowY% w126 h24 vSSOK_AutoClickDate%idx% Choose%chooseDate%, yyyy-MM-dd
        Gui, SSOKAutoClick:Add, DropDownList, x264 y%rowY% w62 vSSOK_AutoClickAmPm%idx% AltSubmit Choose%chooseAmPm%, 오전|오후
        Gui, SSOKAutoClick:Add, Edit, x334 y%rowY% w34 h24 Center Limit2 vSSOK_AutoClickH%idx%, % SSOK_AutoClickH%idx%
        Gui, SSOKAutoClick:Add, Text, x370 y%rowY% w10 h24 +0x200, :
        Gui, SSOKAutoClick:Add, Edit, x380 y%rowY% w34 h24 Center Limit2 vSSOK_AutoClickM%idx%, % SSOK_AutoClickM%idx%
        Gui, SSOKAutoClick:Add, Text, x416 y%rowY% w10 h24 +0x200, :
        Gui, SSOKAutoClick:Add, Edit, x426 y%rowY% w34 h24 Center Limit2 vSSOK_AutoClickS%idx%, % SSOK_AutoClickS%idx%
        Gui, SSOKAutoClick:Add, Edit, x470 y%rowY% w56 h24 Center vSSOK_AutoClickX%idx%, % SSOK_AutoClickX%idx%
        Gui, SSOKAutoClick:Add, Edit, x536 y%rowY% w56 h24 Center vSSOK_AutoClickY%idx%, % SSOK_AutoClickY%idx%
        Gui, SSOKAutoClick:Add, Button, x602 y%rowY% w78 h24 gSSOK_AutoClick_FindRange%idx%, 좌표찾기
        Gui, SSOKAutoClick:Add, Edit, x688 y%rowY% w260 h24 vSSOK_AutoClickText%idx%, % SSOK_AutoClickText%idx%
    }
    Gui, SSOKAutoClick:Add, Text, x30 y510 w918 h36 c555555, 사용 체크한 회차를 지정 일시에 한 번 실행합니다. 오전 12시 = 자정 / 오후 12시 = 정오.`n텍스트가 비어 있으면 클릭만 합니다. 절전 등으로 실행 시각이 2초 넘게 지나면 해당 예약은 건너뜁니다.
    Gui, SSOKAutoClick:Add, Button, x30 y552 w90 h30 gSSOK_AutoClick_StartSchedule, 시작
    Gui, SSOKAutoClick:Add, Button, x132 y552 w90 h30 gSSOK_AutoClick_StopSchedule, 중지
    Gui, SSOKAutoClick:Add, Text, x240 y556 w700 h24 vSSOK_AutoClickScheduleStatus c005BAC, 대기 중
    Gui, SSOKAutoClick:Add, Text, x24 y610 w930 h24 vSSOK_AutoClickStatus c777777, 두 영역의 시작 / 중지는 각각 독립적으로 동작합니다.
    Gosub, SSOK_AutoClick_UpdateRangeText
    Gosub, SSOK_AutoClick_ApplyIntervalEnabled
    Gosub, SSOK_AutoClick_SaveSettings
    SSOK_Tool_GetSidebarAttachedGuiPos(980, 644, SSOK_AutoClickWinX, SSOK_AutoClickWinY)
    Gui, SSOKAutoClick:Show, x%SSOK_AutoClickWinX% y%SSOK_AutoClickWinY% w980 h644, SSOK 자동 마우스 클릭
return

SSOK_AutoClick_FindInterval:
    SSOK_AutoClickFindIndex := 0
    Gosub, SSOK_AutoClick_FindRange
return

SSOK_AutoClick_FindRange1:
    SSOK_AutoClickFindIndex := 1
    Gosub, SSOK_AutoClick_FindRange
return

SSOK_AutoClick_FindRange2:
    SSOK_AutoClickFindIndex := 2
    Gosub, SSOK_AutoClick_FindRange
return

SSOK_AutoClick_FindRange3:
    SSOK_AutoClickFindIndex := 3
    Gosub, SSOK_AutoClick_FindRange
return

SSOK_AutoClick_FindRange4:
    SSOK_AutoClickFindIndex := 4
    Gosub, SSOK_AutoClick_FindRange
return

SSOK_AutoClick_FindRange5:
    SSOK_AutoClickFindIndex := 5
    Gosub, SSOK_AutoClick_FindRange
return

SSOK_AutoClick_FindRange:
    Gui, SSOKAutoClick:Submit, NoHide
    if (SSOK_AutoClickFindIndex < 0 || SSOK_AutoClickFindIndex > 5)
        SSOK_AutoClickFindIndex := 1
    CoordMode, Mouse, Screen
    SSOK_AutoClickFindActive := 1
    SSOK_AutoClickFindWaitRelease := 1
    SSOK_AutoClickFindClickDown := 0
    if (SSOK_AutoClickFindIndex = 0)
    {
        SSOK_AutoClickSetRadioPair(SSOK_AutoClickModeCursorHwnd, SSOK_AutoClickModeCoordHwnd, 2)
        SSOK_AutoClickMode := 2
        SSOK_AutoClickFindLabel := "클릭 간격"
    }
    else
    {
        SSOK_AutoClickSetRadioPair(SSOK_AutoClickTimeModeCursorHwnd, SSOK_AutoClickTimeModeCoordHwnd, 2)
        SSOK_AutoClickTimeMode := 2
        SSOK_AutoClickFindLabel := SSOK_AutoClickFindIndex . "회차"
    }
    GuiControl, SSOKAutoClick:, SSOK_AutoClickStatus, %SSOK_AutoClickFindLabel% 좌표 찾기 중
    SetTimer, SSOK_AutoClick_FindCoordTrack, 40
    SSOK_AutoClickTip := SSOK_AutoClickFindLabel . " 좌표 찾기 시작`n마우스를 움직이면 현재 좌표가 표시됩니다.`n원하는 위치에서 왼쪽 클릭: X, Y 입력`n취소: Esc 또는 오른쪽 클릭"
    ToolTip, %SSOK_AutoClickTip%
return

SSOK_AutoClick_FindCoordTrack:
    if (!SSOK_AutoClickFindActive)
    {
        SetTimer, SSOK_AutoClick_FindCoordTrack, Off
        return
    }
    CoordMode, Mouse, Screen
    MouseGetPos, SSOK_AutoClickNowX, SSOK_AutoClickNowY

    if (GetKeyState("Esc", "P") || GetKeyState("RButton", "P"))
    {
        SSOK_AutoClickFindActive := 0
        SetTimer, SSOK_AutoClick_FindCoordTrack, Off
        GuiControl, SSOKAutoClick:, SSOK_AutoClickStatus, 좌표 찾기 취소됨
        SSOK_AutoClickTip := "좌표 찾기를 취소했습니다."
        ToolTip, %SSOK_AutoClickTip%
        SetTimer, SSOK_AutoClick_ClearToolTip, -1200
        return
    }

    if (GetKeyState("LButton", "P"))
    {
        if (!SSOK_AutoClickFindWaitRelease && !SSOK_AutoClickFindClickDown)
        {
            SSOK_AutoClickFindClickDown := 1
            idx := SSOK_AutoClickFindIndex
            if (idx = 0)
            {
                SSOK_AutoClickIX := SSOK_AutoClickNowX
                SSOK_AutoClickIY := SSOK_AutoClickNowY
                SSOK_AutoClickDoneText := "클릭 간격 좌표가 입력되었습니다.`n좌표: " . SSOK_AutoClickIX . ", " . SSOK_AutoClickIY
                GuiControl, SSOKAutoClick:, SSOK_AutoClickStatus, 클릭 간격 좌표 입력 완료
            }
            else
            {
                SSOK_AutoClickX%idx% := SSOK_AutoClickNowX
                SSOK_AutoClickY%idx% := SSOK_AutoClickNowY
                SSOK_AutoClickDoneText := idx . "회차 좌표가 입력되었습니다.`n좌표: " . SSOK_AutoClickX%idx% . ", " . SSOK_AutoClickY%idx%
                GuiControl, SSOKAutoClick:, SSOK_AutoClickStatus, %idx%회차 좌표 입력 완료
            }
            SSOK_AutoClickFindActive := 0
            SetTimer, SSOK_AutoClick_FindCoordTrack, Off
            Gosub, SSOK_AutoClick_UpdateRangeText
            Gosub, SSOK_AutoClick_SaveSettings
            ToolTip, %SSOK_AutoClickDoneText%
            SetTimer, SSOK_AutoClick_ClearToolTip, -1500
        }
        return
    }
    else
    {
        SSOK_AutoClickFindWaitRelease := 0
        SSOK_AutoClickFindClickDown := 0
    }

    SSOK_AutoClickTip := SSOK_AutoClickFindLabel . " 좌표 찾기 중`n현재 좌표: " . SSOK_AutoClickNowX . ", " . SSOK_AutoClickNowY . "`n원하는 위치에서 왼쪽 클릭: X, Y 입력`n취소: Esc 또는 오른쪽 클릭"
    ToolTip, %SSOK_AutoClickTip%
return

SSOK_AutoClick_ClearToolTip:
    ToolTip
return

SSOK_AutoClickSetRadioPair(cursorHwnd, coordHwnd, selected)
{
    if (cursorHwnd != "")
        DllCall("SendMessage", "ptr", cursorHwnd, "uint", 0xF1, "ptr", selected = 1 ? 1 : 0, "ptr", 0)
    if (coordHwnd != "")
        DllCall("SendMessage", "ptr", coordHwnd, "uint", 0xF1, "ptr", selected = 2 ? 1 : 0, "ptr", 0)
}

SSOK_AutoClick_UpdateRangeText:
    GuiControl, SSOKAutoClick:, SSOK_AutoClickIX, %SSOK_AutoClickIX%
    GuiControl, SSOKAutoClick:, SSOK_AutoClickIY, %SSOK_AutoClickIY%
    Loop, 5
    {
        idx := A_Index
        GuiControl, SSOKAutoClick:, SSOK_AutoClickX%idx%, % SSOK_AutoClickX%idx%
        GuiControl, SSOKAutoClick:, SSOK_AutoClickY%idx%, % SSOK_AutoClickY%idx%
    }

return

SSOK_AutoClick_ToggleInterval:
    GuiControlGet, SSOK_AutoClickEnabled, SSOKAutoClick:, SSOK_AutoClickEnabled
    Gosub, SSOK_AutoClick_ApplyIntervalEnabled
    Gosub, SSOK_AutoClick_SaveSettings
return

SSOK_AutoClick_ApplyIntervalEnabled:
    SSOK_AutoClickEnableCommand := (SSOK_AutoClickEnabled ? "Enable" : "Disable")
    for _, controlName in ["SSOK_AutoClickIntervalValue", "SSOK_AutoClickIntervalUnit", "SSOK_AutoClickIntervalFind", "SSOK_AutoClickIntervalStart", "SSOK_AutoClickIX", "SSOK_AutoClickIY"]
        GuiControl, SSOKAutoClick:%SSOK_AutoClickEnableCommand%, %controlName%
    for _, radioHwnd in [SSOK_AutoClickModeCursorHwnd, SSOK_AutoClickModeCoordHwnd]
        DllCall("EnableWindow", "Ptr", radioHwnd, "Int", SSOK_AutoClickEnabled)
    if (!SSOK_AutoClickEnabled)
    {
        Gosub, SSOK_AutoClick_Stop
        GuiControl, SSOKAutoClick:, SSOK_AutoClickIntervalStatus, 사용 안 함
    }
    else if (!SSOK_AutoClickRunning)
        GuiControl, SSOKAutoClick:, SSOK_AutoClickIntervalStatus, 대기 중 - 시작 버튼을 누르세요.
return

SSOK_AutoClick_Start:
    Gui, SSOKAutoClick:Submit, NoHide
    if (!SSOK_AutoClickEnabled)
        return
    if (!SSOK_AutoClickIntervalSeconds(SSOK_AutoClickIntervalValue, SSOK_AutoClickIntervalUnit, SSOK_AutoClickSec))
    {
        MsgBox, 48, SSOK 자동 마우스 클릭, 반복 간격은 0.1초 이상인 숫자로 입력해 주세요. 최대 약 596시간까지 설정할 수 있습니다.
        return
    }
    if (SSOK_AutoClickSec > 0 && SSOK_AutoClickMode = 2)
    {
        SSOK_AutoClickIX := Trim(SSOK_AutoClickIX)
        SSOK_AutoClickIY := Trim(SSOK_AutoClickIY)
        if !(RegExMatch(SSOK_AutoClickIX, "^-?\d+$") && RegExMatch(SSOK_AutoClickIY, "^-?\d+$"))
        {
            MsgBox, 48, SSOK 자동 마우스 클릭, 1번의 X / Y 좌표를 숫자로 입력해 주세요.
            return
        }
    }
    Gosub, SSOK_AutoClick_Stop
    SSOK_AutoClickIntervalRun := {mode: SSOK_AutoClickMode, x: SSOK_AutoClickIX, y: SSOK_AutoClickIY}
    SSOK_AutoClickTimerMs := Max(100, Round(SSOK_AutoClickSec * 1000))
    Gosub, SSOK_AutoClick_SaveSettings
    SSOK_AutoClickRunning := 1
    SetTimer, SSOK_AutoClick_DoClick, %SSOK_AutoClickTimerMs%
    SSOK_AutoClickUnitName := ["초", "분", "시간"][SSOK_AutoClickIntervalUnit]
    GuiControl, SSOKAutoClick:, SSOK_AutoClickIntervalStatus, % SSOK_AutoClickIntervalValue . SSOK_AutoClickUnitName . "마다 클릭 실행 중"

return

SSOK_AutoClick_Stop:
    SSOK_AutoClickRunning := 0
    SetTimer, SSOK_AutoClick_DoClick, Off
    GuiControl, SSOKAutoClick:, SSOK_AutoClickIntervalStatus, 중지됨
return

SSOK_AutoClick_StartSchedule:
    Gui, SSOKAutoClick:Submit, NoHide
    SSOK_AutoClickPending := []
    SSOK_AutoClickStartStamp := A_Now
    Loop, 5
    {
        idx := A_Index
        if (SSOK_AutoClickUse%idx% != 1)
            continue
        if (!SSOK_AutoClickMakeStamp(SSOK_AutoClickDate%idx%, SSOK_AutoClickAmPm%idx%, SSOK_AutoClickH%idx%, SSOK_AutoClickM%idx%, SSOK_AutoClickS%idx%, runStamp))
        {
            MsgBox, 48, SSOK 자동 마우스 클릭, %idx%회차의 날짜와 오전/오후를 선택하고 01~12시 / 00~59분 / 00~59초로 입력해 주세요.
            return
        }
        if (runStamp <= SSOK_AutoClickStartStamp)
        {
            MsgBox, 48, SSOK 자동 마우스 클릭, %idx%회차의 예약 시각이 이미 지났습니다. 현재보다 이후의 날짜와 시간을 지정해 주세요.
            return
        }
        runX := Trim(SSOK_AutoClickX%idx%)
        runY := Trim(SSOK_AutoClickY%idx%)
        if (SSOK_AutoClickTimeMode = 2 && !(RegExMatch(runX, "^-?\d+$") && RegExMatch(runY, "^-?\d+$")))
        {
            MsgBox, 48, SSOK 자동 마우스 클릭, %idx%회차의 X / Y 좌표를 숫자로 입력해 주세요.
            return
        }
        SSOK_AutoClickPending.Push({index: idx, stamp: runStamp, mode: SSOK_AutoClickTimeMode, x: runX, y: runY, text: SSOK_AutoClickText%idx%, done: false})
    }
    if (!SSOK_AutoClickPending.Length())
    {
        MsgBox, 48, SSOK 자동 마우스 클릭, 실행할 회차의 사용을 체크해 주세요.
        return
    }
    Gosub, SSOK_AutoClick_StopSchedule
    SSOK_AutoClickScheduleRun := SSOK_AutoClickPending
    Gosub, SSOK_AutoClick_SaveSettings
    SSOK_AutoClickScheduleRunning := 1
    SSOK_AutoClickCompleted := 0
    SSOK_AutoClickMissed := 0
    SetTimer, SSOK_AutoClick_CheckSchedule, 100
    GuiControl, SSOKAutoClick:, SSOK_AutoClickScheduleStatus, 예약 대기 중 - 지정한 날짜 / 시간에 한 번 실행
return

SSOK_AutoClick_StopSchedule:
    SSOK_AutoClickScheduleRunning := 0
    SetTimer, SSOK_AutoClick_CheckSchedule, Off
    GuiControl, SSOKAutoClick:, SSOK_AutoClickScheduleStatus, 중지됨
return

SSOK_AutoClick_DoClick:
    Critical
    if (!SSOK_AutoClickRunning || SSOK_AutoClickFindActive)
        return
    SSOK_AutoClickExecute(SSOK_AutoClickIntervalRun)
return

SSOK_AutoClick_CheckSchedule:
    Critical
    if (!SSOK_AutoClickScheduleRunning || SSOK_AutoClickFindActive)
        return
    for _, action in SSOK_AutoClickScheduleRun
    {
        dueState := SSOK_AutoClickDueState(action, A_Now)
        if (dueState = 0)
            continue
        action.done := true
        if (dueState = 1)
        {
            SSOK_AutoClickExecute(action)
            SSOK_AutoClickCompleted += 1
        }
        else
            SSOK_AutoClickMissed += 1
    }
    SSOK_AutoClickRemaining := SSOK_AutoClickScheduleRun.Length() - SSOK_AutoClickCompleted - SSOK_AutoClickMissed
    if (!SSOK_AutoClickRemaining)
    {
        SSOK_AutoClickScheduleRunning := 0
        SetTimer, SSOK_AutoClick_CheckSchedule, Off
    }
    GuiControl, SSOKAutoClick:, SSOK_AutoClickScheduleStatus, % "대기 " . SSOK_AutoClickRemaining . " / 실행 완료 " . SSOK_AutoClickCompleted . " / 시간 경과 " . SSOK_AutoClickMissed

return

SSOK_AutoClick_SaveSettings:
    Gui, SSOKAutoClick:Submit, NoHide
    SSOK_AutoClickIni := SSOK_IniFile
    if (!SSOK_AutoClickEnabled)
        SSOK_AutoClickSec := 0
    else
        SSOK_AutoClickIntervalSeconds(SSOK_AutoClickIntervalValue, SSOK_AutoClickIntervalUnit, SSOK_AutoClickSec)
    IniWrite, %SSOK_AutoClickEnabled%, %SSOK_AutoClickIni%, AutoClick, IntervalEnabled
    IniWrite, %SSOK_AutoClickIntervalValue%, %SSOK_AutoClickIni%, AutoClick, IntervalValue
    IniWrite, %SSOK_AutoClickIntervalUnit%, %SSOK_AutoClickIni%, AutoClick, IntervalUnit
    IniWrite, %SSOK_AutoClickSec%, %SSOK_AutoClickIni%, AutoClick, Sec
    IniWrite, %SSOK_AutoClickMode%, %SSOK_AutoClickIni%, AutoClick, Mode
    IniWrite, %SSOK_AutoClickTimeMode%, %SSOK_AutoClickIni%, AutoClick, TimeMode
    IniWrite, %SSOK_AutoClickIX%, %SSOK_AutoClickIni%, AutoClick, IX
    IniWrite, %SSOK_AutoClickIY%, %SSOK_AutoClickIni%, AutoClick, IY
    IniWrite, 2, %SSOK_AutoClickIni%, AutoClick, CoordOneVer
    Loop, 5
    {
        idx := A_Index
        IniWrite, % SSOK_AutoClickUse%idx%, %SSOK_AutoClickIni%, AutoClick, Use%idx%
        IniWrite, % SSOK_AutoClickX%idx%, %SSOK_AutoClickIni%, AutoClick, X%idx%
        IniWrite, % SSOK_AutoClickY%idx%, %SSOK_AutoClickIni%, AutoClick, Y%idx%
        IniWrite, % SubStr(SSOK_AutoClickDate%idx%, 1, 8), %SSOK_AutoClickIni%, AutoClick, Date%idx%
        IniWrite, % SSOK_AutoClickAmPm%idx%, %SSOK_AutoClickIni%, AutoClick, AmPm%idx%
        IniWrite, % SSOK_AutoClickH%idx%, %SSOK_AutoClickIni%, AutoClick, H%idx%
        IniWrite, % SSOK_AutoClickM%idx%, %SSOK_AutoClickIni%, AutoClick, M%idx%
        IniWrite, % SSOK_AutoClickS%idx%, %SSOK_AutoClickIni%, AutoClick, S%idx%
        SSOK_AutoClickTextHex := SSOK_AutoClickEncodeText(SSOK_AutoClickText%idx%)
        IniWrite, %SSOK_AutoClickTextHex%, %SSOK_AutoClickIni%, AutoClick, TextHex%idx%
    }
return

SSOK_AutoClickExecute(action)
{
    CoordMode, Mouse, Screen
    if (action.mode = 2)
    {
        x := action.x + 0
        y := action.y + 0
        Click, %x%, %y%
    }
    else
        Click
    if (action.text != "")
    {
        ; Keep the click and literal Unicode input together, even with both timers active.
        Sleep, 100
        text := action.text
        SendInput, {Text}%text%
    }
}

SSOK_AutoClickEncodeText(text)
{
    hex := ""
    Loop, % StrLen(text)
        hex .= Format("{:04X}", NumGet(&text + (A_Index - 1) * 2, 0, "UShort"))
    return hex
}

SSOK_AutoClickDecodeText(hex)
{
    if (hex = "" || Mod(StrLen(hex), 4) || !RegExMatch(hex, "^[0-9A-Fa-f]+$"))
        return ""
    count := StrLen(hex) // 4
    VarSetCapacity(buffer, (count + 1) * 2, 0)
    Loop, %count%
        NumPut("0x" . SubStr(hex, (A_Index - 1) * 4 + 1, 4), buffer, (A_Index - 1) * 2, "UShort")
    return StrGet(&buffer, count, "UTF-16")
}

SSOK_AutoClickIntervalSeconds(value, unit, ByRef seconds)
{
    value := Trim(value)
    if (!RegExMatch(value, "^[0-9]+(\.[0-9]+)?$") || (unit != 1 && unit != 2 && unit != 3))
        return false
    candidate := value * (unit = 3 ? 3600 : unit = 2 ? 60 : 1)
    if (candidate < 0.1 || candidate * 1000 > 2147483647)
        return false
    seconds := candidate
    return true
}

SSOK_AutoClickValidDate(date)
{
    date := SubStr(date, 1, 8)
    if (!RegExMatch(date, "^\d{8}$"))
        return false
    stamp := date . "000000"
    if stamp is not time
        return false
    return true
}

SSOK_AutoClickMakeStamp(date, ampm, hh, mm, ss, ByRef stamp)
{
    date := SubStr(date, 1, 8)
    hh := Trim(hh), mm := Trim(mm), ss := Trim(ss)
    if (!SSOK_AutoClickValidDate(date) || (ampm != 1 && ampm != 2))
        return false
    if !(RegExMatch(hh, "^\d{1,2}$") && RegExMatch(mm, "^\d{1,2}$") && RegExMatch(ss, "^\d{1,2}$"))
        return false
    if (hh < 1 || hh > 12 || mm > 59 || ss > 59)
        return false
    hour24 := Mod(hh, 12) + (ampm = 2 ? 12 : 0)
    stamp := date . Format("{:02}{:02}{:02}", hour24, mm + 0, ss + 0)
    return true
}

SSOK_AutoClickDueState(action, now)
{
    if (action.done || now < action.stamp)
        return 0
    elapsed := now
    EnvSub, elapsed, % action.stamp, Seconds
    return (elapsed <= 2 ? 1 : -1)
}

SSOK_AutoClickPad2(value)
{
    value := Trim(value)
    if (value = "" || value = "ERROR")
        value := "00"
    if RegExMatch(value, "^\d{1,2}$")
        return Format("{:02}", value + 0)
    return "00"
}
SSOKAutoClickGuiEscape:
SSOKAutoClickGuiClose:
    Gosub, SSOK_AutoClick_Stop
    Gosub, SSOK_AutoClick_StopSchedule
    Gosub, SSOK_AutoClick_SaveSettings
    SSOK_AutoClickFindActive := 0
    SetTimer, SSOK_AutoClick_DoClick, Off
    SetTimer, SSOK_AutoClick_FindCoordTrack, Off
    ToolTip
    Gui, SSOKAutoClick:Destroy
    SSOK_AutoClickHwnd := ""
return

; =========================================================
; Hidden Menu - 학교 검색 / 교육청 업무담당 조회
; =========================================================
SSOK_SchoolSearch_Show:
    Gui, SSOKSchool:Destroy
    Gui, SSOKSchool:+AlwaysOnTop +ToolWindow +MinSize920x540
    Gui, SSOKSchool:Color, F7FBFF
    ; 공공데이터포털의 현재 공식값을 fallback으로 먼저 표시하고
    ; 창이 뜬 뒤 포털 페이지에서 최신 메타데이터를 다시 읽어 갱신합니다.
    SSOK_SchoolDataTitle := "세종특별자치시교육청_세종시 관내 학교급별 현황 안내_20260702"
    SSOK_SchoolDataMeta := "관리부서: 교육복지과    전체: 173건`n등록일: 2025.09.17.    수정일: 2026.07.02.`n업데이트: 연간    차기등록: 2027.07.30.    (공공데이터포털)"
    Gui, SSOKSchool:Font, s12 bold, Malgun Gothic
    Gui, SSOKSchool:Add, Text, x18 y12 w710 h30 c005BAC +0x200 vSSOK_SchoolDataTitleText, %SSOK_SchoolDataTitle%
    Gui, SSOKSchool:Font, s8 norm, Malgun Gothic
    Gui, SSOKSchool:Add, Text, x748 y4 w425 h62 c555555 Right vSSOK_SchoolDataMetaText, %SSOK_SchoolDataMeta%
    Gui, SSOKSchool:Font, s9 norm, Malgun Gothic
    Gui, SSOKSchool:Add, Text, x20 y64 w60 h24 +0x200, 검색어
    Gui, SSOKSchool:Add, Edit, x82 y62 w420 h26 vSSOK_SchoolSearchQuery
    Gui, SSOKSchool:Add, Button, x510 y61 w80 h28 Default gSSOK_SchoolSearch_DoSearch, 검색
    Gui, SSOKSchool:Add, Text, x20 y98 w1145 h38 vSSOK_SchoolSearchStatus c777777, 공공데이터포털 학교 정보를 불러오는 중입니다...
    Gui, SSOKSchool:Add, ListView, x18 y146 w1145 h410 vSSOK_SchoolSearchLV gSSOK_SchoolSearch_LVClick Grid AltSubmit, 구분|학교명|지역명|전화|팩스|학급수|학생수|교원수|주소|홈페이지
    SSOK_Tool_GetSidebarAttachedGuiPos(1180, 610, SSOK_SchoolSearchWinX, SSOK_SchoolSearchWinY)
    Gui, SSOKSchool:Show, x%SSOK_SchoolSearchWinX% y%SSOK_SchoolSearchWinY% w1180 h610, %SSOK_SchoolDataTitle%
    ; 창이 완전히 표시되기 전에 API를 바로 호출하면 첫 호출에서만 400/999류 오류가 뜨는 경우가 있어
    ; 자동 불러오기는 조금 늦추고, 최초 자동 호출 실패 시 팝업 없이 한 번 더 재시도합니다.
    SSOK_SchoolSearch_IsAutoLoading := 0
    SSOK_SchoolSearch_AutoRetryDone := 0
    SetTimer, SSOK_SchoolSearch_AutoLoad, -700
    ; 데이터포털 메타데이터는 별도로 읽어 상단 제목/날짜/건수를 최신화

SetTimer, SSOK_SchoolSearch_LoadPortalMeta, -120
return

SSOK_SchoolSearch_LoadPortalMeta:
    SSOK_SchoolSearch_UpdatePortalMeta()
return

SSOK_SchoolSearch_AutoLoad:
    SSOK_SchoolSearch_IsAutoLoading := 1
    Gosub, SSOK_SchoolSearch_DoSearch
    SSOK_SchoolSearch_IsAutoLoading := 0
return

SSOK_SchoolSearch_DoSearch:
    Gui, SSOKSchool:Submit, NoHide
    if (!IsObject(SSOK_SchoolSearch_AllRecords) || SSOK_SchoolSearch_AllRecords.Length() = 0)
    {
        GuiControl, SSOKSchool:, SSOK_SchoolSearchStatus, 공공데이터 API에서 학교 정보를 불러오는 중...
        SSOK_SchoolSearch_AllRecords := SSOK_SchoolSearch_FetchRecords(errMsg)
        if (!IsObject(SSOK_SchoolSearch_AllRecords) || SSOK_SchoolSearch_AllRecords.Length() = 0)
        {
            if (errMsg = "")
                errMsg := "학교 데이터를 불러오지 못했습니다. API키 또는 네트워크 상태를 확인해 주세요."

            ; Hidden 메뉴에서 학교 검색을 처음 눌렀을 때 자동 호출만 실패하는 경우가 있어
            ; 자동 호출 중에는 오류창을 띄우지 않고 잠시 뒤 한 번 더 시도합니다.
            if (SSOK_SchoolSearch_IsAutoLoading)
            {
                if (!SSOK_SchoolSearch_AutoRetryDone)
                {
                    SSOK_SchoolSearch_AutoRetryDone := 1
                    retryMsg := "첫 API 호출이 지연되어 잠시 후 자동으로 다시 시도합니다..."
                    GuiControl, SSOKSchool:, SSOK_SchoolSearchStatus, %retryMsg%
                    SetTimer, SSOK_SchoolSearch_AutoLoad, -900
                }
                else
                {
                    retryMsg := errMsg . "`n검색 버튼을 누르면 다시 시도합니다."
                    GuiControl, SSOKSchool:, SSOK_SchoolSearchStatus, %retryMsg%
                }
                return
            }

            GuiControl, SSOKSchool:, SSOK_SchoolSearchStatus, %errMsg%
            MsgBox, 48, SSOK 학교 검색, %errMsg%
            return
        }
    }
    SSOK_SchoolSearch_Render(SSOK_SchoolSearchQuery)
return

SSOKSchoolGuiEscape:
SSOKSchoolGuiClose:
    Gui, SSOKSchool:Destroy
return

SSOK_SchoolSearch_LVClick:
    ; 열 제목 클릭 시 정렬을 직접 처리합니다.
    ; 숫자 열(학급수/학생수/교원수)은 문자 정렬이 아니라 숫자 정렬로 강제합니다.
    if (A_GuiEvent = "ColClick")
    {
        SSOK_SchoolSearch_SortByColumn(A_EventInfo)
        return
    }

    ; 홈페이지 열기는 학교명(2번 칸) 또는 홈페이지(10번 칸)를 클릭했을 때만 실행합니다.
    ; 다른 칸을 눌러 정렬/선택할 때 계속 홈페이지가 열리는 현상을 막습니다.
    if (A_GuiEvent != "Normal" && A_GuiEvent != "DoubleClick")
        return
    if (A_EventInfo <= 0)
        return

    clickedCol := SSOK_SchoolSearch_GetClickedColumn()
    if (clickedCol != 2 && clickedCol != 10)
        return

    Gui, SSOKSchool:Default
    Gui, SSOKSchool:ListView, SSOK_SchoolSearchLV
    LV_GetText(schoolName, A_EventInfo, 2)
    LV_GetText(homeUrl, A_EventInfo, 10)
    schoolName := Trim(schoolName)
    homeUrl := Trim(homeUrl)

    url := SSOK_SchoolSearch_NormalizeHomepageUrl(homeUrl)
    if (url = "")
    {
        if (schoolName = "")
            return
        query := SSOK_SchoolSearch_BuildHomepageQuery(schoolName)
        if (query = "")
            return
        url := "https://duckduckgo.com/?q=" . SSOK_Tool_QU_UrlEncode("!ducky " . query)
    }

    if (schoolName != "")
        GuiControl, SSOKSchool:, SSOK_SchoolSearchStatus, %schoolName% 홈페이지를 여는 중...
    SSOK_Tool_OpenUrlPreferred(url)
return

SSOK_EduOfficeSearch_Show:
    ; 교육청 업무담당 조회: 업무명 검색이 기본 선택된 부서 업무 페이지를 엽니다.
    SSOK_Tool_OpenUrlPreferred(SSOK_EduOfficeSearch_GetUrl())
return

SSOK_EduOfficeSearch_OpenStaffPage:
    SSOK_Tool_OpenUrlPreferred(SSOK_EduOfficeSearch_GetUrl())
return

SSOK_EduOfficeSearch_OpenOfficePhone:
    SSOK_Tool_OpenUrlPreferred(SSOK_EduOfficeSearch_GetUrl())
return

SSOK_QU_OpenSchoolSearchFromMenu:
    if (!SSOK_QU_PinMode)
        Gui, SSOKQuickUrl:Destroy
    Gosub, SSOK_SchoolSearch_Show
return

SSOK_QU_OpenSchoolInfoFromMenu:
    if (!SSOK_QU_PinMode)
        Gui, SSOKQuickUrl:Destroy
    SSOK_Tool_OpenUrlPreferred("https://www.schoolinfo.go.kr/ei/ss/pneiss_a08_s0.do?SIDO_CODE=3611000000")
return

SSOK_QU_OpenSchoolInfo2FromMenu:
    if (!SSOK_QU_PinMode)
        Gui, SSOKQuickUrl:Destroy
    SSOK_OpenSchoolInfo2ForSejongElementary()
return

SSOK_QU_OpenLocalFinanceInfoFromMenu:
    if (!SSOK_QU_PinMode)
        Gui, SSOKQuickUrl:Destroy
    SSOK_OpenLocalFinanceInfoForSejongElementary()
return

SSOK_QU_OpenEduOfficeSearchFromMenu:
    if (!SSOK_QU_PinMode)
        Gui, SSOKQuickUrl:Destroy
    Gosub, SSOK_EduOfficeSearch_Show
return

SSOK_QU_OpenSchoolSupportInfoFromMenu:
    if (!SSOK_QU_PinMode)
        Gui, SSOKQuickUrl:Destroy
    SSOK_Tool_OpenUrlPreferred("https://sssc.sje.go.kr/sssc/cm/conts/contsView.do?mi=201304&contsId=201058")
return

SSOK_QU_OpenContractInfoFromMenu:
    if (!SSOK_QU_PinMode)
        Gui, SSOKQuickUrl:Destroy
    Gosub, SSOK_QU_OpenContractInfo
return

SSOK_QU_OpenContractInfo:
    SSOK_Tool_OpenUrlPreferred("https://www.sje.go.kr/sje/ir/selectCntrInfoList.do?mi=52495")
return

SSOK_OpenSchoolInfo2ForSejongElementary()
{
    url := "https://www.schoolinfo.go.kr/ng/go/pnnggo_a01_l2.do"
    browserExe := SSOK_Tool_OpenUrlPreferred(url)
    if (browserExe = "")
        return false

    Sleep, 4800
    SSOK_Tool_ACC_ActivateBrowser(browserExe)
    Sleep, 300

    ; 학교기본정보를 불러온 뒤 초등학교와 세종특별자치시교육청을 선택합니다.
    ; 시도교육청 선택 변경 시 해당 조건으로 데이터 검색이 바로 실행됩니다.
    script := "(function(){var a=document.getElementById('openDataTitle0');if(!a)return;a.click();var n=0,t=setInterval(function(){n++;var k=document.getElementById('schulKndCode_0');if(k&&k.options.length>1){clearInterval(t);k.value='02';if(window.jQuery)jQuery(k).trigger('change');else k.dispatchEvent(new Event('change',{bubbles:true}));var m=0,u=setInterval(function(){m++;var o=document.getElementById('lctnScCode_0'),has=false;if(o){for(var i=0;i<o.options.length;i++)if(o.options[i].value=='08'){has=true;break;}}if(has){clearInterval(u);o.value='08';if(window.jQuery)jQuery(o).trigger('change');else o.dispatchEvent(new Event('change',{bubbles:true}));o.scrollIntoView({block:'center'});}else if(m>50)clearInterval(u);},150);}else if(n>50)clearInterval(t);},150);})()"
    SSOK_RunJavascriptInActiveBrowser(script)
    return true
}
SSOK_OpenLocalFinanceInfoForSejongElementary()
{
    url := "https://www.eduinfo.go.kr/portal/theme/schCmprPage.do"
    browserExe := SSOK_Tool_OpenUrlPreferred(url)
    if (browserExe = "")
        return false

    ; 페이지의 서울 기본 검색이 끝난 뒤 세종 검색으로 바꿉니다.
    Sleep, 5200
    SSOK_Tool_ACC_ActivateBrowser(browserExe)
    Sleep, 300

    ; 세종 > 세종특별자치시 > 초를 선택하고 검색 버튼을 누릅니다.
    script := "(function(){var e=document.getElementById('eduOffcDivCd'),s=document.getElementById('sggCd'),k=document.getElementById('schlKndCd'),b=document.getElementById('search_btn');if(!e||!s||!k||!b)return;e.value='I10';if(window.jQuery)jQuery(e).trigger('change');else e.dispatchEvent(new Event('change',{bubbles:true}));var n=0,t=setInterval(function(){n++;var v='';for(var i=1;i<s.options.length;i++){if(s.options[i].value=='3611000000'){v='3611000000';break;}}if(v||n>40){clearInterval(t);if(!v||!s.options.length)return;s.value=v||s.options[1].value;k.value='E';b.click();}},150);})()"
    SSOK_RunJavascriptInActiveBrowser(script)
    return true
}
SSOK_RunJavascriptInActiveBrowser(script)
{
    savedClipboard := ClipboardAll
    Clipboard := script
    ClipWait, 1
    SendInput, ^l
    Sleep, 100
    SendInput, {Text}javascript:
    SendInput, ^v
    Sleep, 100
    SendInput, {Enter}
    Sleep, 300
    Clipboard := savedClipboard
    return true
}
SSOK_EduOfficeSearch_GetUrl()
{
    return "https://www.sje.go.kr/sje/ad/ofcrk/ofcrkDeptInfo.do?deptSn=476&mi=52203&srchOpt=W"
}

SSOK_EduOfficeSearch_GetSearchUrl(query := "")
{
    return SSOK_EduOfficeSearch_GetUrl()
}


SSOK_SchoolSearch_GetPortalUrl()
{
    return "https://www.data.go.kr/data/15050938/fileData.do"
}

SSOK_SchoolSearch_UpdatePortalMeta()
{
    global SSOK_SchoolDataTitle, SSOK_SchoolDataMeta

    meta := SSOK_SchoolSearch_FetchPortalMeta(err)

    if (!IsObject(meta) || !meta.ok)
        return false

    SSOK_SchoolDataTitle := meta.name

    metaText := "관리부서: " . meta.department
    if (meta.totalRows != "")
        metaText .= "    전체: " . meta.totalRows . "건"

    metaText .= "`n등록일: " . SSOK_SchoolSearch_FormatPortalDate(meta.registered)
        . "    수정일: " . SSOK_SchoolSearch_FormatPortalDate(meta.modified)

    metaText .= "`n업데이트: " . meta.updateCycle
    if (meta.nextDate != "")
        metaText .= "    차기등록: " . SSOK_SchoolSearch_FormatPortalDate(meta.nextDate)
    metaText .= "    (공공데이터포털)"

    SSOK_SchoolDataMeta := metaText

    GuiControl, SSOKSchool:, SSOK_SchoolDataTitleText, %SSOK_SchoolDataTitle%
    GuiControl, SSOKSchool:, SSOK_SchoolDataMetaText, %SSOK_SchoolDataMeta%

    return true
}

SSOK_SchoolSearch_FetchPortalMeta(ByRef errMsg)
{
    errMsg := ""
    url := SSOK_SchoolSearch_GetPortalUrl()

    try
    {
        req := ComObjCreate("WinHttp.WinHttpRequest.5.1")
        req.SetTimeouts(3000, 3000, 6000, 6000)
        req.Open("GET", url, false)
        req.SetRequestHeader("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) SSOK/1.0")
        req.SetRequestHeader("Accept-Language", "ko-KR,ko;q=0.9")
        req.Send()

        if (req.Status < 200 || req.Status >= 400)
        {
            errMsg := "공공데이터포털 메타정보 응답 오류: HTTP " . req.Status
            return {ok:false}
        }

        ; data.go.kr은 UTF-8이므로 ResponseBody를 명시적으로 UTF-8로 읽습니다.
        html := SSOK_SchoolSearch_ResponseBodyToUtf8(req.ResponseBody)

        if (html = "")
            html := req.ResponseText . ""

        if (html = "")
        {
            errMsg := "공공데이터포털 메타정보를 읽지 못했습니다."
            return {ok:false}
        }

        plain := SSOK_SchoolSearch_HtmlToPlainText(html)

        ; 한 페이지 안에 파일데이터/오픈API 정보가 모두 있으므로
        ; 첫 번째 '파일데이터 정보' 영역을 기준으로 파싱합니다.
        filePos := InStr(plain, "파일데이터 정보")
        apiPos := InStr(plain, "오픈API 정보", false, filePos + 1)

        if (filePos > 0)
        {
            if (apiPos > filePos)
                section := SubStr(plain, filePos, apiPos - filePos)
            else
                section := SubStr(plain, filePos)
        }
        else
            section := plain

        name := SSOK_SchoolSearch_MetaValue(section, "파일데이터명", "분류체계")
        department := SSOK_SchoolSearch_MetaValue(section, "관리부서명", "관리부서 전화번호")
        updateCycle := SSOK_SchoolSearch_MetaValue(section, "업데이트 주기", "차기 등록 예정일")
        nextDate := SSOK_SchoolSearch_MetaValue(section, "차기 등록 예정일", "상세 및 제공정보")
        totalRows := SSOK_SchoolSearch_MetaValue(section, "전체 행", "키워드")
        registered := SSOK_SchoolSearch_MetaValue(section, "등록일", "수정일")
        modified := SSOK_SchoolSearch_MetaValue(section, "수정일", "기타 유의사항")

        name := SSOK_SchoolSearch_CleanMetaValue(name)
        department := SSOK_SchoolSearch_CleanMetaValue(department)
        updateCycle := SSOK_SchoolSearch_CleanMetaValue(updateCycle)
        nextDate := SSOK_SchoolSearch_CleanMetaValue(nextDate)
        totalRows := SSOK_SchoolSearch_CleanMetaValue(totalRows)
        registered := SSOK_SchoolSearch_CleanMetaValue(registered)
        modified := SSOK_SchoolSearch_CleanMetaValue(modified)

        ; 포털 구조가 조금 바뀌더라도 핵심값이 없으면 기존 fallback을 유지
        if (name = "" || registered = "" || modified = "")
        {
            errMsg := "공공데이터포털 메타정보 구조를 해석하지 못했습니다."
            return {ok:false}
        }

        if (department = "")
            department := "교육복지과"
        if (updateCycle = "")
            updateCycle := "연간"

        return {ok:true
            , name:name
            , department:department
            , updateCycle:updateCycle
            , nextDate:nextDate
            , totalRows:totalRows
            , registered:registered
            , modified:modified}
    }
    catch e
    {
        errMsg := e.Message
        return {ok:false}
    }
}

SSOK_SchoolSearch_ResponseBodyToUtf8(body)
{
    try
    {
        stream := ComObjCreate("ADODB.Stream")
        stream.Type := 1
        stream.Open()
        stream.Write(body)
        stream.Position := 0
        stream.Type := 2
        stream.Charset := "utf-8"
        text := stream.ReadText()
        stream.Close()
        return text
    }
    catch e
    {
        return ""
    }
}

SSOK_SchoolSearch_HtmlToPlainText(html)
{
    try
    {
        doc := ComObjCreate("HTMLFile")
        doc.Open()
        doc.Write(html)
        doc.Close()

        if IsObject(doc.body)
            plain := doc.body.innerText . ""
        else
            plain := ""
    }
    catch e
    {
        plain := ""
    }

    if (plain = "")
    {
        plain := RegExReplace(html, "is)<script\b[^>]*>.*?</script>", " ")
        plain := RegExReplace(plain, "is)<style\b[^>]*>.*?</style>", " ")
        plain := RegExReplace(plain, "is)<br\s*/?>", "`n")
        plain := RegExReplace(plain, "is)</(li|p|div|dt|dd|tr|h\d)>", "`n")
        plain := RegExReplace(plain, "is)<[^>]+>", " ")
        plain := StrReplace(plain, "&nbsp;", " ")
        plain := StrReplace(plain, "&#160;", " ")
        plain := StrReplace(plain, "&amp;", "&")
    }

    plain := StrReplace(plain, "`r", "")
    plain := RegExReplace(plain, "[ `t]+", " ")
    plain := RegExReplace(plain, " *`n *", "`n")
    plain := RegExReplace(plain, "`n{2,}", "`n")

    return Trim(plain)
}

SSOK_SchoolSearch_MetaValue(section, label, nextLabel)
{
    p1 := InStr(section, label)

    if (!p1)
        return ""

    p1 += StrLen(label)

    p2 := InStr(section, nextLabel, false, p1)

    if (!p2)
        return ""

    return Trim(SubStr(section, p1, p2 - p1))
}

SSOK_SchoolSearch_CleanMetaValue(value)
{
    s := Trim(value . "")
    s := RegExReplace(s, "^[\s:：\-]+", "")
    s := RegExReplace(s, "[\s`r`n]+", " ")
    return Trim(s)
}

SSOK_SchoolSearch_FormatPortalDate(value)
{
    s := Trim(value . "")

    if RegExMatch(s, "(\d{4})[-./](\d{1,2})[-./](\d{1,2})", m)
        return Format("{:04}.{:02}.{:02}.", m1 + 0, m2 + 0, m3 + 0)

    return s
}


SSOK_SchoolSearch_GetApiEndpoint()
{
    global SSOK_IniFile
    defaultEndpoint := "https://api.odcloud.kr/api/15050938/v1/uddi:d9e0a016-4299-4471-a54b-ade5e74d5aa6"
    IniRead, endpoint, %SSOK_IniFile%, SchoolSearch, ApiEndpoint, %defaultEndpoint%
    endpoint := Trim(endpoint)
    if (endpoint = "" || endpoint = "ERROR" || !InStr(endpoint, "/15050938/v1/uddi:d9e0a016-4299-4471-a54b-ade5e74d5aa6"))
        endpoint := defaultEndpoint
    return endpoint
}

SSOK_SchoolSearch_GetServiceKey()
{
    ; 학교검색 API 인증키는 사용자가 새로 제공한 실제 서비스키로 고정합니다.
    ; 기존 ini에 남아 있는 예전 키 때문에 400/401이 반복되지 않도록 ini 값을 사용하지 않습니다.
    return "230ae6fe40480dce9f264334da7b436e300be9d6ce2ba45772563b6eb5a42854"
}

SSOK_SchoolSearch_GetServiceKeys()
{
    ; 새 인증키만 사용합니다.
    keys := []
    keys.Push("230ae6fe40480dce9f264334da7b436e300be9d6ce2ba45772563b6eb5a42854")
    return keys
}

SSOK_SchoolSearch_KeyExists(keys, key)
{
    for _, item in keys
    {
        if (item = key)
            return true
    }
    return false
}

SSOK_SchoolSearch_FetchRecords(ByRef errMsg)
{
    errMsg := ""
    endpoint := SSOK_SchoolSearch_GetApiEndpoint()
    serviceKeys := SSOK_SchoolSearch_GetServiceKeys()
    maxRecords := 200
    ; 실제 PC에서 메뉴 안의 검색 버튼은 serviceKey 쿼리 방식으로 정상 표출되므로
    ; 최초 자동 호출도 같은 방식부터 먼저 시도하고, 필요할 때만 Authorization 헤더 방식을 보조로 시도합니다.
    perPage := 100
    authModes := ["query", "header"]

    for _, serviceKey in serviceKeys
    {
        encodedKey := SSOK_Tool_QU_UrlEncode(serviceKey)

        for _, authMode in authModes
        {
            records := []
            seenSchools := {}
            totalCount := 0
            page := 1
            keyErr := ""

            Loop, 50
            {
                url := endpoint . "?page=" . page . "&perPage=" . perPage . "&returnType=JSON"
                if (authMode = "query")
                    url .= "&serviceKey=" . encodedKey

                body := SSOK_SchoolSearch_HttpGet(url, pageErr, serviceKey, authMode)
                if (body = "")
                {
                    if (records.Length() = 0)
                        keyErr := pageErr
                    break
                }

                if (!InStr(body, Chr(34) . "data" . Chr(34)))
                {
                    if (records.Length() = 0)
                        keyErr := "공공데이터 API 응답에 data 항목이 없습니다. API키 또는 엔드포인트를 확인해 주세요."
                    break
                }

                pageRecords := SSOK_SchoolSearch_ParseRecords(body)
                if (!IsObject(pageRecords) || pageRecords.Length() = 0)
                    break

                for _, rec in pageRecords
                {
                    if (records.Length() >= maxRecords)
                        break
                    dedupeKey := SSOK_SchoolSearch_DedupeKey(rec)
                    if (seenSchools.HasKey(dedupeKey))
                        continue
                    seenSchools[dedupeKey] := 1
                    records.Push(rec)
                }

                if (totalCount = 0)
                    totalCount := SSOK_SchoolSearch_JsonNumber(body, "totalCount")

                if (records.Length() >= maxRecords)
                    break
                if (totalCount > 0)
                {
                    if (records.Length() >= totalCount)
                        break
                }
                else if (pageRecords.Length() < perPage)
                    break

                page++
            }

            if (records.Length() > 0)
                return records
            if (keyErr != "")
                errMsg := keyErr
        }
    }

    if (errMsg = "" || InStr(errMsg, "HTTP 401") || InStr(errMsg, "등록되지 않은 인증키"))
    {
        errMsg := "공공데이터 API 인증 오류"
        errMsg .= "`nserviceKey 쿼리 방식과 Authorization 헤더 방식을 모두 시도했습니다."
        errMsg .= "`n그래도 거부되면 공공데이터포털 활용신청/승인 상태 또는 실제 서비스키를 확인해 주세요."
    }
    return []
}

SSOK_SchoolSearch_DedupeKey(rec)
{
    key := Trim(rec.name . "|" . rec.kind . "|" . rec.addr)
    if (key = "||")
        key := Trim(rec.kind . " " . rec.addr)
    key := RegExReplace(key, "\s+", "")
    StringLower, key, key
    if (key = "")
        key := "__empty__" . A_TickCount . A_Index
    return key
}
SSOK_SchoolSearch_HttpGet(url, ByRef errMsg, serviceKey := "", authMode := "query")
{
    errMsg := ""
    try
        req := ComObjCreate("WinHttp.WinHttpRequest.5.1")
    catch
    {
        errMsg := "WinHttp 객체를 만들 수 없어 공공데이터 API를 호출하지 못했습니다."
        return ""
    }
    try
    {
        req.Open("GET", url, false)
        req.SetTimeouts(5000, 5000, 10000, 10000)
        req.SetRequestHeader("Accept", "application/json")
        ; serviceKey 쿼리 방식일 때는 Authorization 헤더를 넣지 않습니다. 둘을 동시에 넣으면 일부 odcloud API에서 HTTP 400이 날 수 있습니다.
        if (serviceKey != "" && authMode = "header")
            req.SetRequestHeader("Authorization", serviceKey)
        req.Send()
        status := req.Status
        body := req.ResponseText
    }
    catch
    {
        errMsg := "공공데이터 API 호출에 실패했습니다. 네트워크 또는 인증키를 확인해 주세요."
        return ""
    }
    if (status < 200 || status >= 300)
    {
        modeText := (authMode = "header") ? "Authorization 헤더 방식" : "serviceKey 쿼리 방식"
        errMsg := "공공데이터 API 응답 오류: HTTP " . status . " / " . modeText
        bodyPreview := Trim(RegExReplace(body, "\s+", " "))
        if (bodyPreview != "")
        {
            if (StrLen(bodyPreview) > 180)
                bodyPreview := SubStr(bodyPreview, 1, 180) . "..."
            errMsg .= "`n" . bodyPreview
        }
        return ""
    }
    return body
}

SSOK_SchoolSearch_SortByColumn(col)
{
    global SSOK_SchoolSearch_LastSortCol, SSOK_SchoolSearch_LastSortDesc

    if (col <= 0)
        return

    Gui, SSOKSchool:Default
    Gui, SSOKSchool:ListView, SSOK_SchoolSearchLV

    if (SSOK_SchoolSearch_LastSortCol = col)
        SSOK_SchoolSearch_LastSortDesc := !SSOK_SchoolSearch_LastSortDesc
    else
    {
        SSOK_SchoolSearch_LastSortCol := col
        SSOK_SchoolSearch_LastSortDesc := 0
    }

    sortOpt := SSOK_SchoolSearch_LastSortDesc ? "SortDesc" : "Sort"
    if (col = 6 || col = 7 || col = 8)
        LV_ModifyCol(col, "Integer " . sortOpt)
    else
        LV_ModifyCol(col, sortOpt)
}

SSOK_SchoolSearch_GetClickedColumn()
{
    GuiControlGet, hLV, SSOKSchool:Hwnd, SSOK_SchoolSearchLV
    if (hLV = "")
        return 0
    CoordMode, Mouse, Screen
    MouseGetPos, mx, my
    VarSetCapacity(pt, 8, 0)
    NumPut(mx, pt, 0, "Int")
    NumPut(my, pt, 4, "Int")
    DllCall("ScreenToClient", "Ptr", hLV, "Ptr", &pt)
    VarSetCapacity(hit, 32, 0)
    NumPut(NumGet(pt, 0, "Int"), hit, 0, "Int")
    NumPut(NumGet(pt, 4, "Int"), hit, 4, "Int")
    SendMessage, 0x1039, 0, &hit,, ahk_id %hLV%
    return NumGet(hit, 16, "Int") + 1
}

SSOK_SchoolSearch_NormalizeHomepageUrl(homeUrl)
{
    cleanUrl := Trim(homeUrl)
    if (cleanUrl = "" || cleanUrl = "-" || cleanUrl = ".")
        return ""
    cleanUrl := StrReplace(cleanUrl, " ", "")
    cleanUrl := StrReplace(cleanUrl, "`t", "")
    if RegExMatch(cleanUrl, "i)^https?://")
        return cleanUrl
    if RegExMatch(cleanUrl, "i)^www\.")
        return "https://" . cleanUrl
    if RegExMatch(cleanUrl, "i)^([a-z0-9-]+\.)+[a-z]{2,}(:\d+)?(/.*)?$")
        return "https://" . cleanUrl
    return ""
}

SSOK_SchoolSearch_BuildHomepageQuery(schoolName)
{
    cleanName := Trim(schoolName)
    if (cleanName = "")
        return ""
    if (SSOK_SchoolSearch_HasSameSchoolName(cleanName))
        return "세종 " . cleanName . " 홈페이지"
    return cleanName . " 홈페이지"
}

SSOK_SchoolSearch_HasSameSchoolName(schoolName)
{
    global SSOK_SchoolSearch_AllRecords
    count := 0
    if (!IsObject(SSOK_SchoolSearch_AllRecords))
        return false
    for _, rec in SSOK_SchoolSearch_AllRecords
    {
        if (Trim(rec.name) = schoolName)
        {
            count++
            if (count >= 2)
                return true
        }
    }
    return false
}
SSOK_SchoolSearch_JsonNumber(jsonText, key)
{
    q := Chr(34)
    pattern := q . key . q . "\s*:\s*([0-9]+)"
    if RegExMatch(jsonText, pattern, m)
        return m1 + 0
    return 0
}
SSOK_SchoolSearch_ParseRecords(jsonText)
{
    records := []
    dataPos := InStr(jsonText, Chr(34) . "data" . Chr(34))
    if (!dataPos)
        return records
    arrStart := InStr(jsonText, "[", false, dataPos)
    if (!arrStart)
        return records

    depth := 0
    inString := false
    escaped := false
    objStart := 0
    jsonLen := StrLen(jsonText)
    Loop, % jsonLen - arrStart
    {
        idx := arrStart + A_Index
        ch := SubStr(jsonText, idx, 1)
        if (inString)
        {
            if (escaped)
                escaped := false
            else if (ch = "\")
                escaped := true
            else if (ch = Chr(34))
                inString := false
            continue
        }
        if (ch = Chr(34))
        {
            inString := true
            continue
        }
        if (ch = "{")
        {
            if (depth = 0)
                objStart := idx
            depth++
        }
        else if (ch = "}")
        {
            depth--
            if (depth = 0 && objStart > 0)
            {
                objText := SubStr(jsonText, objStart, idx - objStart + 1)
                rec := SSOK_SchoolSearch_RecordFromJson(objText)
                if (rec.name != "" || rec.addr != "")
                    records.Push(rec)
                objStart := 0
            }
        }
        else if (ch = "]" && depth = 0)
            break
    }
    return records
}

SSOK_SchoolSearch_RecordFromJson(objText)
{
    rec := {}
    rec.name := SSOK_SchoolSearch_JsonValue(objText, "학교명")
    rec.tel := SSOK_SchoolSearch_JsonValue(objText, "학교전화번호")
    rec.fax := SSOK_SchoolSearch_JsonValue(objText, "학교팩스번호")
    rec.classes := SSOK_SchoolSearch_OnlyDigits(SSOK_SchoolSearch_JsonValue(objText, "학급수"))
    rec.students := SSOK_SchoolSearch_OnlyDigits(SSOK_SchoolSearch_JsonValue(objText, "학생수"))
    rec.teachers := SSOK_SchoolSearch_OnlyDigits(SSOK_SchoolSearch_JsonValue(objText, "교원수"))
    rec.addr := SSOK_SchoolSearch_JsonValue(objText, "주소")
    rec.region := SSOK_SchoolSearch_GetRegion(objText, rec.addr)
    rec.home := SSOK_SchoolSearch_JsonValue(objText, "홈페이지주소")
    rec.kind := SSOK_SchoolSearch_JsonValue(objText, "학교구분")
    return rec
}

SSOK_SchoolSearch_GetRegion(objText, addr)
{
    region := SSOK_SchoolSearch_JsonValue(objText, "지역명")
    if (region = "")
        region := SSOK_SchoolSearch_JsonValue(objText, "지역")
    if (region = "")
        region := SSOK_SchoolSearch_JsonValue(objText, "읍면동")
    if (region = "")
        region := SSOK_SchoolSearch_JsonValue(objText, "행정동")
    if (region != "")
        return region
    if RegExMatch(addr, "([가-힣0-9]+(읍|면|동|리))", m)
        return m1
    return ""
}
SSOK_SchoolSearch_JsonValue(objText, key)
{
    q := Chr(34)
    pattern := q . key . q . "\s*:\s*" . q . "((?:\\.|[^" . q . "])*)" . q
    if RegExMatch(objText, pattern, m)
        return SSOK_SchoolSearch_JsonUnescape(m1)
    pattern := q . key . q . "\s*:\s*([^,}]+)"
    if RegExMatch(objText, pattern, m)
        return Trim(m1, " `t`r`n" . q)
    return ""
}

SSOK_SchoolSearch_JsonUnescape(text)
{
    while RegExMatch(text, "\\u([0-9A-Fa-f]{4})", m)
        text := StrReplace(text, m, Chr("0x" . m1))
    text := StrReplace(text, "\/", "/")
    text := StrReplace(text, "\" . Chr(34), Chr(34))
    text := StrReplace(text, "\r", "`r")
    text := StrReplace(text, "\n", "`n")
    text := StrReplace(text, "\t", "`t")
    text := StrReplace(text, "\\", "\")
    return text
}

SSOK_SchoolSearch_OnlyDigits(value)
{
    value := Trim(value)
    value := StrReplace(value, ",")
    value := RegExReplace(value, "[^0-9]", "")
    return value
}

SSOK_SchoolSearch_RecordMatches(rec, query)
{
    query := Trim(query)
    if (query = "")
        return true
    hay := rec.kind . " " . rec.name . " " . rec.region . " " . rec.tel . " " . rec.fax . " " . rec.addr . " " . rec.home
    StringLower, hay, hay
    StringLower, query, query
    return InStr(hay, query)
}

SSOK_SchoolSearch_Render(query)
{
    global SSOK_SchoolSearch_AllRecords
    Gui, SSOKSchool:Default
    LV_Delete()
    shown := 0
    total := 0
    if (IsObject(SSOK_SchoolSearch_AllRecords))
    {
        total := SSOK_SchoolSearch_AllRecords.Length()
        for _, rec in SSOK_SchoolSearch_AllRecords
        {
            if (!SSOK_SchoolSearch_RecordMatches(rec, query))
                continue
            LV_Add("", rec.kind, rec.name, rec.region, rec.tel, rec.fax, rec.classes, rec.students, rec.teachers, rec.addr, rec.home)
            shown++
        }
    }
    LV_ModifyCol(1, 65)
    LV_ModifyCol(2, 160)
    LV_ModifyCol(3, 85)
    LV_ModifyCol(4, 100)
    LV_ModifyCol(5, 100)
    LV_ModifyCol(6, 60)
    LV_ModifyCol(6, "Integer")
    LV_ModifyCol(7, 60)
    LV_ModifyCol(7, "Integer")
    LV_ModifyCol(8, 60)
    LV_ModifyCol(8, "Integer")
    LV_ModifyCol(9, 350)
    LV_ModifyCol(10, 230)
    statusText := "검색 결과 " . shown . "건 / 불러온 목록 " . total . "건 (기본 200건)"
    GuiControl, SSOKSchool:, SSOK_SchoolSearchStatus, %statusText%
}
SSOKAdvancedGuiEscape:
SSOKAdvancedGuiClose:
    Gosub, SSOK_Advanced_SaveMovedPos
    SetTimer, SSOK_Advanced_TrackMovedPos, Off
    Gui, SSOKAdvanced:Destroy
    SSOK_AdvancedHwnd := ""
return

SSOK_Advanced_TrackMovedPos:
    if (SSOK_AdvancedHwnd = "")
    {
        SetTimer, SSOK_Advanced_TrackMovedPos, Off
        return
    }
    WinGetPos, SSOK_AdvancedNowX, SSOK_AdvancedNowY,,, ahk_id %SSOK_AdvancedHwnd%
    if (SSOK_AdvancedNowX = "" || SSOK_AdvancedNowY = "")
    {
        SetTimer, SSOK_Advanced_TrackMovedPos, Off
        return
    }
    if (SSOK_AdvancedNowX != SSOK_AdvancedSavedX || SSOK_AdvancedNowY != SSOK_AdvancedSavedY)
    {
        SSOK_AdvancedSavedX := SSOK_AdvancedNowX
        SSOK_AdvancedSavedY := SSOK_AdvancedNowY
        SSOK_AdvancedCustomPos := 1
        SSOK_SaveHiddenMenuPositionIni()
    }
return

SSOK_Advanced_SaveMovedPos:
    if (SSOK_AdvancedHwnd != "")
    {
        WinGetPos, SSOK_AdvancedSavedX, SSOK_AdvancedSavedY,,, ahk_id %SSOK_AdvancedHwnd%
        if (SSOK_AdvancedSavedX != "" && SSOK_AdvancedSavedY != "")
        {
            SSOK_AdvancedCustomPos := 1
            SSOK_SaveHiddenMenuPositionIni()
        }
    }
return

SSOK_SaveHiddenMenuPositionIni()
{
    global SSOK_AdvancedCustomPos, SSOK_AdvancedSavedX, SSOK_AdvancedSavedY
    posIni := SSOK_IniFile
    IniWrite, %SSOK_AdvancedCustomPos%, %posIni%, HiddenMenuPosition, CustomPos
    IniWrite, %SSOK_AdvancedSavedX%, %posIni%, HiddenMenuPosition, X
    IniWrite, %SSOK_AdvancedSavedY%, %posIni%, HiddenMenuPosition, Y
}

; =========================================================
; Win + F9 : Gemini 바로 열기
; - 블록 지정 시: 선택 문구를 Gemini 입력창에 검색어/질문으로 붙여넣기
; - 블록 미지정 시: Gemini 새 탭만 열기
; - Chrome → Edge → 기본 브라우저 순으로 실행
; =========================================================
#F9::
    SSOK_ToolDynamicLabel := "SSOK_WinHelp_CancelDirect"
    if IsLabel(SSOK_ToolDynamicLabel)
        Gosub, %SSOK_ToolDynamicLabel%
    Gosub, SSOK_DoF9
return

SSOK_DoF9:
    ClipSavedF9 := ClipboardAll
    ; 블록 지정 여부 확인
    f9Text := ""
    if (SSOK_Tool_CopyClipboardText(f9RawText, 0.35, 2) && f9RawText != "")
        f9Text := Trim(f9RawText)

    Clipboard := ClipSavedF9

    if (f9Text = "")
    {
        SSOK_OpenGeminiBlankPreferred()
        return
    }

    SSOK_OpenGeminiAndPaste(f9Text)
return

SSOK_OpenGeminiBlankPreferred()
{
    SSOK_Tool_OpenUrlPreferred("https://gemini.google.com/app")
}

SSOK_OpenGeminiAndPaste(queryText)
{
    ClipSavedGemini := ClipboardAll

    browserExe := SSOK_Tool_OpenUrlPreferred("https://gemini.google.com/app")
    if (browserExe = "")
        Sleep, 1800

    if (browserExe != "" && browserExe != "default")
        WinWaitActive, ahk_exe %browserExe%, , 8

    ; 페이지 로드 여유 대기 후 선택 문구 입력
    Sleep, 1800
    if (!SSOK_Tool_SetClipboardTextWithWait(queryText, 0.7, 3))
    {
        Clipboard := ClipSavedGemini
        return
    }
    Send, ^v
    Sleep, 250
    Clipboard := ClipSavedGemini
}



; Gemini AI 도우미 본문
; - 실행 단축키: Win+F3
; =========================================================
SSOK_DoF3:
    ; Win+F3을 먼저 누른 뒤 블록 지정하는 흐름도 지원하기 위해
    ; AI 메뉴를 띄우기 전 현재 작업창을 기억해 둠
    SSOK_AI_TargetHwnd := WinExist("A")
    if (SSOK_SidebarTargetHwnd != "")
        SSOK_AI_TargetHwnd := SSOK_SidebarTargetHwnd

    ClipSaved := ClipboardAll
    SSOK_AI_ClipboardText := Trim(Clipboard)
    Clipboard := ""

    ; 기존 방식 지원: 블록 지정/복사 후 Win+F3 실행
    ; 포커스가 늦게 돌아오는 경우가 있어 2회 확인
    Sleep, 120
    SendInput, ^c
    ClipWait, 0.8

    SSOK_AI_SelectedText := ""
    if (!ErrorLevel && Clipboard != "")
    {
        SSOK_AI_SelectedText := Trim(Clipboard)
    }
    else
    {
        Clipboard := ""
        Sleep, 120
        SendInput, ^c
        ClipWait, 0.8
        if (!ErrorLevel && Clipboard != "")
            SSOK_AI_SelectedText := Trim(Clipboard)
    }

    if (SSOK_AI_SelectedText = "")
        SSOK_AI_SelectedText := SSOK_AI_ClipboardText
    Clipboard := ClipSaved
    Gosub, SSOK_ShowGeminiAIMenu
return

SSOK_ShowGeminiAIMenu:
    Gosub, SSOK_AI_LoadSites
    Gui, SSOKGeminiAI:Destroy
    Gui, SSOKGeminiAI:+AlwaysOnTop +ToolWindow -MinimizeBox +HwndSSOK_AI_GuiHwnd
    Gui, SSOKGeminiAI:Color, F7FBFF
    Gui, SSOKGeminiAI:Font, s17 bold, Malgun Gothic
    Gui, SSOKGeminiAI:Add, Text, x20 y28 w640 h34 c005BAC Center, SSOK Gemini AI 도우미
    Gui, SSOKGeminiAI:Font, s9 norm, Malgun Gothic
    Gui, SSOKGeminiAI:Add, Text, x20 y76 w640 h24 c555555 Center, 작성을 원하는 문구를 블럭 지정하고 아래 버튼을 선택하면, Gemini에 프롬프트가 자동 입력됩니다.
    Gui, SSOKGeminiAI:Font, s11 bold, Malgun Gothic
    Gui, SSOKGeminiAI:Add, GroupBox, x30 y116 w300 h180 c005BAC, 기안문
    Gui, SSOKGeminiAI:Add, GroupBox, x350 y116 w300 h180 c005BAC, 계획서
    Gui, SSOKGeminiAI:Font, s10 bold, Malgun Gothic
    Gui, SSOKGeminiAI:Add, Button, x40 y160 w280 h54 gSSOK_AI_DraftMemo, 1. AI 작성
    Gui, SSOKGeminiAI:Add, Button, x360 y160 w280 h54 gSSOK_AI_PlanDoc, 1. AI 작성
    Gui, SSOKGeminiAI:Add, Button, x40 y226 w280 h54 gSSOK_AI_ReportConvert1, 2. HWP 양식 변환
    Gui, SSOKGeminiAI:Add, Button, x360 y226 w280 h54 gSSOK_AI_ReportConvert2, 2. HWP 양식 변환

    Gui, SSOKGeminiAI:Font, s9 norm, Malgun Gothic
    Gui, SSOKGeminiAI:Add, Text, x40 y315 w600 h22 c777777, 블록 지정하지 않아도 Gemini에서 원하는 문구를 작성할 수 있습니다.

    Gui, SSOKGeminiAI:Font, s9 bold, Malgun Gothic
    Gui, SSOKGeminiAI:Add, Button, x40 y337 w116 h30 gSSOK_AI_OpenSite1, %SSOK_AI_SiteName1%
    Gui, SSOKGeminiAI:Add, Button, x164 y337 w116 h30 gSSOK_AI_OpenSite2, %SSOK_AI_SiteName2%
    Gui, SSOKGeminiAI:Add, Button, x288 y337 w116 h30 gSSOK_AI_OpenSite3, %SSOK_AI_SiteName3%
    Gui, SSOKGeminiAI:Add, Button, x412 y337 w116 h30 gSSOK_AI_OpenSite4, %SSOK_AI_SiteName4%
    Gui, SSOKGeminiAI:Add, Button, x536 y337 w116 h30 gSSOK_AI_OpenSite5, %SSOK_AI_SiteName5%

    Gui, SSOKGeminiAI:Font, s10 bold, Malgun Gothic
    Gui, SSOKGeminiAI:Add, GroupBox, x30 y382 w620 h205 c005BAC, AI 사이트 바로가기 / 이름·주소 수정
    Gui, SSOKGeminiAI:Font, s8 norm, Malgun Gothic
    Gui, SSOKGeminiAI:Add, Text, x60 y408 w120 h18 c005BAC Center, 이름
    Gui, SSOKGeminiAI:Add, Text, x190 y408 w300 h18 c005BAC Center, 주소

    Gui, SSOKGeminiAI:Font, s9 norm, Malgun Gothic
    Gui, SSOKGeminiAI:Add, Text, x40 y433 w24 h24 c005BAC Center, 1
    Gui, SSOKGeminiAI:Add, Edit, x60 y429 w120 h28 vSSOK_AI_SiteNameEdit1, %SSOK_AI_SiteName1%
    Gui, SSOKGeminiAI:Add, Edit, x190 y429 w300 h28 vSSOK_AI_SiteUrlEdit1, %SSOK_AI_SiteUrl1%
    Gui, SSOKGeminiAI:Add, Button, x500 y428 w135 h30 gSSOK_AI_OpenSite1, 저장&&열기

    Gui, SSOKGeminiAI:Add, Text, x40 y464 w24 h24 c005BAC Center, 2
    Gui, SSOKGeminiAI:Add, Edit, x60 y460 w120 h28 vSSOK_AI_SiteNameEdit2, %SSOK_AI_SiteName2%
    Gui, SSOKGeminiAI:Add, Edit, x190 y460 w300 h28 vSSOK_AI_SiteUrlEdit2, %SSOK_AI_SiteUrl2%
    Gui, SSOKGeminiAI:Add, Button, x500 y459 w135 h30 gSSOK_AI_OpenSite2, 저장&&열기

    Gui, SSOKGeminiAI:Add, Text, x40 y495 w24 h24 c005BAC Center, 3
    Gui, SSOKGeminiAI:Add, Edit, x60 y491 w120 h28 vSSOK_AI_SiteNameEdit3, %SSOK_AI_SiteName3%
    Gui, SSOKGeminiAI:Add, Edit, x190 y491 w300 h28 vSSOK_AI_SiteUrlEdit3, %SSOK_AI_SiteUrl3%
    Gui, SSOKGeminiAI:Add, Button, x500 y490 w135 h30 gSSOK_AI_OpenSite3, 저장&&열기

    Gui, SSOKGeminiAI:Add, Text, x40 y526 w24 h24 c005BAC Center, 4
    Gui, SSOKGeminiAI:Add, Edit, x60 y522 w120 h28 vSSOK_AI_SiteNameEdit4, %SSOK_AI_SiteName4%
    Gui, SSOKGeminiAI:Add, Edit, x190 y522 w300 h28 vSSOK_AI_SiteUrlEdit4, %SSOK_AI_SiteUrl4%
    Gui, SSOKGeminiAI:Add, Button, x500 y521 w135 h30 gSSOK_AI_OpenSite4, 저장&&열기

    Gui, SSOKGeminiAI:Add, Text, x40 y557 w24 h24 c005BAC Center, 5
    Gui, SSOKGeminiAI:Add, Edit, x60 y553 w120 h28 vSSOK_AI_SiteNameEdit5, %SSOK_AI_SiteName5%
    Gui, SSOKGeminiAI:Add, Edit, x190 y553 w300 h28 vSSOK_AI_SiteUrlEdit5, %SSOK_AI_SiteUrl5%
    Gui, SSOKGeminiAI:Add, Button, x500 y552 w135 h30 gSSOK_AI_OpenSite5, 저장&&열기

    Gui, SSOKGeminiAI:Font, s8 norm, Malgun Gothic
    Gui, SSOKGeminiAI:Add, Text, x40 y602 w400 h18 c999999, 5개 AI 사이트 이름과 주소는 ssok.ini에 저장됩니다.
    Gui, SSOKGeminiAI:Add, Button, x465 y595 w100 h30 gSSOK_AI_SaveSites, 전체 저장
    Gui, SSOKGeminiAI:Add, Text, x350 y632 w290 h24 Right c999999, 저작권: 세종특별자치시교육청 주무관 이명호
    SSOK_Tool_GetSidebarAttachedGuiPos(680, 667, SSOK_AI_WinX, SSOK_AI_WinY)
    Gui, SSOKGeminiAI:Show, x%SSOK_AI_WinX% y%SSOK_AI_WinY% w680 h667, SSOK Gemini AI 도우미
    SetTimer, SSOK_AI_TrackTargetWindow, 200
return

SSOK_AI_EditDoc:
    Gosub, SSOK_AI_CaptureSelectionBeforeRun
    Gui, SSOKGeminiAI:Destroy
    prompt := SSOK_BuildGeminiPrompt("EDIT", SSOK_AI_SelectedText)
    Gosub, SSOK_RunGeminiWithPrompt
return

SSOK_AI_DraftMemo:
    Gosub, SSOK_AI_CaptureSelectionBeforeRun
    Gui, SSOKGeminiAI:Destroy
    prompt := SSOK_BuildGeminiPrompt("MEMO", SSOK_AI_SelectedText)
    Gosub, SSOK_RunGeminiWithPrompt
return

SSOK_AI_PlanDoc:
    Gosub, SSOK_AI_CaptureSelectionBeforeRun
    Gui, SSOKGeminiAI:Destroy
    prompt := SSOK_BuildGeminiPrompt("PLAN", SSOK_AI_SelectedText)
    Gosub, SSOK_RunGeminiWithPrompt
return

SSOK_AI_ReportConvert:
SSOK_AI_ReportConvert2:
    Gosub, SSOK_AI_CaptureSelectionBeforeRun
    Gui, SSOKGeminiAI:Destroy
    reportSource := Trim(SSOK_AI_SelectedText)
    if (reportSource = "")
        reportSource := Trim(Clipboard)
    if (reportSource = "")
    {
        MsgBox, 48, SSOK HWP 양식 변환, Gemini에서 작성된 텍스트를 블록 지정하거나 복사한 뒤 다시 실행해 주세요.
        return
    }
    SSOK_Tool_CreateHwpxReportFromText(reportSource, "ssok_ai_report2_template.hwtx")
return

SSOK_AI_ReportConvert1:
    Gosub, SSOK_AI_CaptureSelectionBeforeRun
    Gui, SSOKGeminiAI:Destroy
    reportSource := Trim(SSOK_AI_SelectedText)
    if (reportSource = "")
        reportSource := Trim(Clipboard)
    if (reportSource = "")
    {
        MsgBox, 48, SSOK HWP 양식 변환, Gemini에서 작성된 텍스트를 블록 지정하거나 복사한 뒤 다시 실행해 주세요.
        return
    }
    SSOK_Tool_CreateHwpxReportFromText(reportSource, "ssok_ai_report1_template.hwtx")
return

SSOK_AI_SearchOnly:
    Gosub, SSOK_AI_CaptureSelectionBeforeRun
    Gui, SSOKGeminiAI:Destroy
    prompt := SSOK_BuildGeminiPrompt("SEARCH", SSOK_AI_SelectedText)
    Gosub, SSOK_RunGeminiWithPrompt
return

SSOK_AI_CaptureSelectionBeforeRun:
    ; 기존 방식과 새 방식 모두 지원
    ; 1) 블록 지정 → Win+F3 → 메뉴 선택
    ; 2) Win+F3 → 블록 지정 → 메뉴 선택
    ; 메뉴 선택 직전에 원래 작업창으로 돌아가 현재 선택영역을 다시 복사함
    ClipSaved3 := ClipboardAll
    clipFallback := Trim(Clipboard)
    capturedSelection := false
    Clipboard := ""
    SetTimer, SSOK_AI_TrackTargetWindow, Off

    Gui, SSOKGeminiAI:Hide
    Sleep, 120

    if (SSOK_AI_TargetHwnd != "")
    {
        WinActivate, ahk_id %SSOK_AI_TargetHwnd%
        WinWaitActive, ahk_id %SSOK_AI_TargetHwnd%,, 1.2
        Sleep, 180
    }

    SendInput, ^c
    ClipWait, 1.0
    if (!ErrorLevel && Clipboard != "")
    {
        SSOK_AI_SelectedText := Trim(Clipboard)
        capturedSelection := true
    }
    else
    {
        Clipboard := ""
        Sleep, 180
        SendInput, ^c
        ClipWait, 1.0
        if (!ErrorLevel && Clipboard != "")
        {
            SSOK_AI_SelectedText := Trim(Clipboard)
            capturedSelection := true
        }
    }

    if (!capturedSelection)
        SSOK_AI_SelectedText := clipFallback != "" ? clipFallback : SSOK_AI_ClipboardText
    Clipboard := ClipSaved3
return

SSOK_AI_TrackTargetWindow:
    activeHwnd := WinExist("A")
    if (activeHwnd != "" && activeHwnd != SSOK_AI_GuiHwnd)
        SSOK_AI_TargetHwnd := activeHwnd
return

; =========================================================
; Win+F3 AI 메뉴 하단 5개 사이트 수정/열기
; - 기본값: ChatGPT, Gemini, Copilot, Perplexity, Claude
; - 저장 위치: ssok.ini [F3AISites]
; =========================================================
SSOK_AI_SetSiteDefaults:
    Loop, 5
    {
        idx := A_Index
        SSOK_AI_GetSiteDefault(idx, defaultName, defaultUrl)
        SSOK_AI_SiteName%idx% := defaultName
        SSOK_AI_SiteUrl%idx% := defaultUrl
    }
return

SSOK_AI_GetSiteDefault(index, ByRef defaultName, ByRef defaultUrl)
{
    defaultName := "AI" . index
    defaultUrl := ""

    if (index = 1)
    {
        defaultName := "제미나이"
        defaultUrl := "https://gemini.google.com/"
    }
    else if (index = 2)
    {
        defaultName := "챗지피티"
        defaultUrl := "https://chatgpt.com/"
    }
    else if (index = 3)
    {
        defaultName := "코파일럿"
        defaultUrl := "https://copilot.microsoft.com/"
    }
    else if (index = 4)
    {
        defaultName := "Perplexity"
        defaultUrl := "https://www.perplexity.ai/"
    }
    else if (index = 5)
    {
        defaultName := "클로드"
        defaultUrl := "https://claude.ai/"
    }
}

SSOK_AI_LoadSites:
    Gosub, SSOK_AI_SetSiteDefaults
    SSOK_AI_Ini := SSOK_IniFile
    if FileExist(SSOK_AI_Ini)
    {
        Loop, 5
        {
            idx := A_Index
            defaultName := SSOK_AI_SiteName%idx%
            defaultUrl := SSOK_AI_SiteUrl%idx%
            IniRead, readName, %SSOK_AI_Ini%, F3AISites, Name%idx%, %defaultName%
            IniRead, readUrl, %SSOK_AI_Ini%, F3AISites, Url%idx%, %defaultUrl%
            if (readName != "ERROR" && Trim(readName) != "")
                SSOK_AI_SiteName%idx% := readName
            if (readUrl != "ERROR")
                SSOK_AI_SiteUrl%idx% := readUrl
        }
    }
return

SSOK_AI_SaveSitesFromGui(showNotice := 0)
{
    global
    Gui, SSOKGeminiAI:Submit, NoHide
    Loop, 5
    {
        idx := A_Index
        nameVar := SSOK_AI_SiteNameEdit%idx%
        urlVar := SSOK_AI_SiteUrlEdit%idx%
        if (Trim(nameVar) = "")
        {
            SSOK_AI_GetSiteDefault(idx, defaultName, defaultUrl)
            nameVar := defaultName
        }
        SSOK_AI_SiteName%idx% := nameVar
        SSOK_AI_SiteUrl%idx% := urlVar
    }
    SSOK_AI_SaveActive := 1
    SSOK_Tool_SaveUnifiedIni()
    SSOK_AI_SaveActive := 0
    if (showNotice)
        MsgBox, 64, SSOK 안내, Win+F3 AI 사이트 5개를 저장했습니다.`n`n저장 위치: ssok.ini
}

SSOK_AI_OpenSiteIndex(index)
{
    global
    SSOK_AI_SaveSitesFromGui(0)
    urlVar := SSOK_AI_SiteUrl%index%
    urlVar := SSOK_Tool_QU_NormalizeUrl(urlVar)
    if (urlVar = "")
    {
        MsgBox, 48, SSOK 안내, AI 사이트 주소가 비어 있습니다.`n`n주소를 입력해 주세요.
        return
    }
    SetTimer, SSOK_AI_TrackTargetWindow, Off
    Gui, SSOKGeminiAI:Destroy
    SSOK_Tool_OpenUrlPreferred(urlVar)
}

SSOK_AI_SaveSites:
    SSOK_AI_SaveSitesFromGui(1)
return

SSOK_AI_OpenSite1:
    SSOK_AI_OpenSiteIndex(1)
return
SSOK_AI_OpenSite2:
    SSOK_AI_OpenSiteIndex(2)
return
SSOK_AI_OpenSite3:
    SSOK_AI_OpenSiteIndex(3)
return
SSOK_AI_OpenSite4:
    SSOK_AI_OpenSiteIndex(4)
return
SSOK_AI_OpenSite5:
    SSOK_AI_OpenSiteIndex(5)
return

SSOK_ShowGeminiResultWindow(resultText)
{
    global SSOK_GeminiDirectResult
    SSOK_GeminiDirectResult := resultText
    Gui, SSOKGeminiRes:Destroy
    Gui, SSOKGeminiRes:New, +AlwaysOnTop +Resize, SSOK AI 결과
    Gui, SSOKGeminiRes:Color, F8FAFC
    Gui, SSOKGeminiRes:Margin, 16, 14
    Gui, SSOKGeminiRes:Font, s10 Norm c1E293B, 맑은 고딕
    Gui, SSOKGeminiRes:Add, Edit, w680 h360 Multi vSSOK_GeminiDirectResult, %resultText%
    Gui, SSOKGeminiRes:Add, Button, xm y+10 w140 h34 gSSOK_GeminiRes_Copy, 결과 복사
    Gui, SSOKGeminiRes:Add, Button, x+10 yp w100 h34 gSSOKGeminiResGuiClose, 닫기
    Gui, SSOKGeminiRes:Show, AutoSize Center
}

SSOK_GeminiRes_Copy:
    GuiControlGet, SSOK_GeminiDirectResult, SSOKGeminiRes:, SSOK_GeminiDirectResult
    Clipboard := SSOK_GeminiDirectResult
    ToolTip, 결과를 복사했습니다.
    SetTimer, SSOK_GeminiRes_TipOff, -1500
return

SSOK_GeminiRes_TipOff:
    ToolTip
return

SSOKGeminiResGuiEscape:
SSOKGeminiResGuiClose:
    Gui, SSOKGeminiRes:Destroy
return
SSOK_RunGeminiWithPrompt:
    ClipSaved2 := ClipboardAll
    if (prompt = "")
        return
    if (SSOK_GetGeminiApiKey() != "")
    {
        ToolTip, Gemini AI 작성 중...
        aiText := SSOK_CallGeminiText(prompt)
        ToolTip
        if (aiText != "")
        {
            SSOK_ShowGeminiResultWindow(aiText)
            return
        }
    }

    ; 첫 실행과 브라우저를 새로 켜는 경우에는 준비 시간을 더 둡니다.
    SSOK_AI_FirstPrompt := !SSOK_AI_PromptBrowserPrepared
    SSOK_AI_HadBrowser := false
    for _, SSOK_AI_BrowserCandidate in SSOK_BrowserCandidates()
    {
        if WinExist("ahk_exe " . SSOK_AI_BrowserCandidate)
            SSOK_AI_HadBrowser := true
    }
    SSOK_AI_WaitSeconds := (SSOK_AI_FirstPrompt || !SSOK_AI_HadBrowser) ? 8 : 3
    browserExe := SSOK_Tool_OpenUrlPreferred("https://gemini.google.com/app")
    if (browserExe = "")
    {
        Clipboard := prompt
        MsgBox, 48, SSOK AI, Gemini를 자동으로 열지 못했습니다.`n브라우저에서 Gemini를 열고 Ctrl+V로 붙여넣어 주세요.`n프롬프트는 클립보드에 복사했습니다.
        return
    }

    Loop, %SSOK_AI_WaitSeconds%
    {
        Sleep, 1000
    }

    ; 새 브라우저가 늦게 뜨거나 다른 창으로 전환된 경우 잘못 붙여넣지 않습니다.
    SSOK_AI_Ready := false
    Loop, 20
    {
        WinGet, SSOK_AI_ActiveProc, ProcessName, A
        WinGetTitle, SSOK_AI_ActiveTitle, A
        if (SSOK_IsKnownBrowserProcess(SSOK_AI_ActiveProc) && InStr(SSOK_AI_ActiveTitle, "Gemini"))
        {
            SSOK_AI_Ready := true
            break
        }
        Sleep, 500
    }
    if (!SSOK_AI_Ready)
    {
        Clipboard := prompt
        MsgBox, 48, SSOK AI, Gemini 창이 준비되지 않아 자동 입력을 멈췄습니다.`n페이지가 열린 뒤 입력창을 클릭하고 Ctrl+V를 눌러 주세요.`n프롬프트는 클립보드에 복사했습니다.
        return
    }
    if (!SSOK_Tool_SetClipboardTextWithWait(prompt, 0.7, 3))
    {
        Clipboard := ClipSaved2
        MsgBox, 48, SSOK AI, Gemini로 보낼 문구를 클립보드에 복사하지 못했습니다.
        return
    }
    Sleep, 150
    SendInput, ^v
    Sleep, 1000
    SSOK_AI_PromptBrowserPrepared := true
    Clipboard := ClipSaved2
return
SSOKGeminiAIGuiEscape:
SSOKGeminiAIGuiClose:
    SetTimer, SSOK_AI_TrackTargetWindow, Off
    Gui, SSOKGeminiAI:Destroy
return

SSOK_BuildGeminiPrompt(mode, selectedText)
{
    selectedText := Trim(selectedText)
    fence := Chr(96) . Chr(96) . Chr(96)

    if (selectedText = "")
        selectedBlock := "[이 문장을 지우고, 요청하고자 하는 내용을 작성해주세요. 예시) 5월 12일 학교 축제용 운영 물품 0 외 0종 구입 또는  OOO 행사 계획 추진 등]"
    else
        selectedBlock := selectedText

    if (mode = "SEARCH")
    {
        if (selectedText = "")
            return ""
        return selectedText
    }

    commonRule =
(
당신은 대한민국 학교 행정실·교무실·교육지원청·시도교육청 공문서 작성 경험이 매우 풍부한 교육행정 전문가입니다.
아래 원문을 바탕으로 K-에듀파인 내부결재·공문서·계획서에 그대로 붙여넣을 수 있는 최종본만 작성해 주세요.


[공문서 작성 기준 우선순위: 매우 중요]
- 공문서 작성 규정, 문서 형식, 번호 체계, 붙임 표기, 끝. 표기, 띄어쓰기, 어문 표현을 판단할 때는 반드시 검색 가능한 최신년도 「행정업무운영 편람」을 최우선 기준으로 삼습니다.
- 표기법, 띄어쓰기, 맞춤법, 문장부호, 외래어·로마자·한글 맞춤법 등 어문 규범은 「국어기본법」 및 국립국어원 어문 규범을 절대 기준으로 삼습니다.
- 기존 관행, 지역별 임의 서식, 오래된 예시보다 최신년도 「행정업무운영 편람」과 「국어기본법」·국립국어원 어문 규범을 우선합니다.
- 기준이 충돌하거나 최신 근거를 확정할 수 없으면 임의로 단정하지 말고 [최신 기준 확인 필요]로 표시합니다.
- 답변 작성 시 최신년도 「행정업무운영 편람」, 「국어기본법」, 국립국어원 어문 규범에 어긋나는 표현·서식은 사용하지 않습니다.

[최우선 목표]
- 사용자가 답변 전체를 복사하여 한글(HWP), K-에듀파인, 메모장에 붙여넣었을 때 1. 2. 3. 가. 나. 다. 1) 2) 3) 가) 나) 다) - 기호가 모두 빠지지 않고 그대로 복사되어야 합니다.
- 답변창에서 1. 2. 3. 숫자 번호가 자동목록으로 처리되어 복사 시 빠지는 문제를 방지하기 위해 최종 답변은 반드시 text 코드블록 안에만 작성합니다.
- 코드블록은 코드 작성 목적이 아니라 HWP, K-에듀파인, 메모장에 번호까지 그대로 복사되도록 하기 위한 일반 텍스트 보관용입니다.
- 모든 번호와 기호는 키보드로 직접 친 일반 텍스트 문자처럼 출력합니다.

[절대 출력 규칙]
- 최종 답변은 반드시 %fence%text 로 시작하고 %fence% 로 끝납니다.
- 코드블록 밖에는 설명, 안내문, 인사말, 검토 의견을 절대 쓰지 않습니다.
- 일반 Markdown 서식은 금지하되, 복사 안정성을 위한 text 코드블록만 반드시 사용합니다.
- 자동 목록 기능 절대 금지
- 번호 자동 생성 절대 금지
- 표 절대 금지
- 굵게 표시, 제목 서식, 인용문 절대 금지
- 불릿 특수문자(?, ◆, ※, ○, □ 등) 절대 금지
- HTML 태그 절대 금지
- 최종 문서 본문만 코드블록 안에 출력합니다.

[코드블록 복사 안정화 필수 규칙]
- 코드블록 안의 1. 2. 3. 가. 나. 다. 1) 2) 3) 가) 나) 다) - 기호는 모두 실제 키보드 문자로 직접 출력합니다.
- 코드블록 안에서는 자동목록, HTML 목록, 서식 목록을 절대 사용하지 않습니다.
- 코드블록 안의 문서 본문에는 불필요한 빈 줄을 넣지 않습니다.
- 빈 줄 1줄은 본문과 붙임 사이, 즉 붙임 바로 앞에만 넣습니다.
- 붙임이 없는 경우에는 빈 줄 없이 마지막 줄에 끝.만 작성합니다.

[번호 뒤 한 칸 유지 규칙]
- 큰 항목 번호는 '1. 관련:', '2. 본문 문장', '3. 필요한 경우 추가 큰 항목'처럼 번호 뒤에 반드시 한 칸을 띄우고 씁니다.
- 중간 항목은 '  가. 항목명: 내용'처럼 가. 뒤에 반드시 한 칸을 띄우고 씁니다.
- 세부 항목은 '    1) 세부내용: 내용'처럼 1) 뒤에 반드시 한 칸을 띄우고 씁니다.
- 더 낮은 항목은 '      가) 세부내용'처럼 가) 뒤에 반드시 한 칸을 띄우고 씁니다.
- 보조 설명 하이픈은 '    - 보조 설명'처럼 하이픈 뒤에 반드시 한 칸을 둡니다.
- 본문 중 1. 2. 3. / 가. 나. 다. / 1) 2) 3) 항목 사이에는 빈 줄을 절대 넣지 않고, 붙임 바로 앞에만 빈 줄 1줄을 둡니다.

[공문 계층 정렬 규칙]
- 큰 항목은 반드시 맨 왼쪽에서 시작합니다. 앞에 공백을 넣지 않습니다.
1. 관련:
2. 본문 문장
3. 필요한 경우 추가 큰 항목
- 중간 항목은 반드시 앞에 공백 2칸을 둡니다.
  가. 항목명: 내용
  나. 항목명: 내용
  다. 항목명: 내용
  라. 항목명: 내용
- 세부 항목은 반드시 앞에 공백 4칸을 둡니다.
    1) 세부내용: 내용
    2) 세부내용: 내용
    3) 세부내용: 내용
- 더 낮은 항목은 반드시 앞에 공백 6칸을 둡니다.
      가) 세부내용
      나) 세부내용
      다) 세부내용
- 보조 설명 하이픈은 반드시 앞에 공백 4칸을 둡니다.
    - 보조 설명
- 1. 2. 3. / 가. 나. 다. / 1) 2) 3) / 가) 나) 다) / - 의 계층을 서로 섞지 않습니다.
- '개요', '상세 내역', '조치 결과', '향후 계획', '기타사항'은 번호 없는 제목으로 쓰지 말고 반드시 가., 나., 다., 라. 항목 안에 넣습니다.
- 번호 없는 제목형 문단을 만들지 않습니다.

[1.관련 작성 규칙: 매우 중요]
- '1. 관련:'은 반드시 작성합니다.
- 문서 내용을 분석하여 공식 출처에서 실제 존재가 확인되는 근거만 작성합니다.
- 법률, 시행령, 시행규칙은 반드시 국가법령정보센터(law.go.kr)의 현행 국가법령에서 확인된 것만 사용합니다.
- 조례, 교육규칙, 교육청 지침, 자치법규는 반드시 자치법규정보시스템, 국가법령정보센터 자치법규, 세종특별자치시교육청 공식 누리집 등 공식 출처에서 확인된 세종특별자치시 또는 세종특별자치시교육청 근거만 사용합니다.
- 서울특별시, 경기도, 부산광역시 등 타 시도 및 타 시도교육청의 조례·규칙·지침은 절대 관련 근거로 작성하지 않습니다.
- 세종특별자치시교육청 근거를 공식 출처에서 확정할 수 없으면 타 시도 근거로 대체하지 말고 해당 근거 줄을 쓰지 않습니다.
- 가능한 경우 법령명, 시행령명, 시행규칙명, 조문번호, 조문 제목까지 표시합니다.
- 법령명 자체의 존재가 확인되지 않으면 절대 쓰지 않습니다.
- 조문번호나 조문 제목이 확인되지 않으면 조문번호를 지어내지 말고, 확인된 법령명만 쓰거나 해당 근거 줄을 생략합니다.
- 법령은 아래 형식처럼 작성합니다.
  가.「법령명」 제00조(조문 제목)
  나.「법령명 시행령」 제00조(조문 제목)
  다.「법령명 시행규칙」 제00조(조문 제목)
- 문서번호 근거가 있으면 법령보다 앞에 쓸 수 있습니다.
- 사용자가 원문에 제공하지 않은 학교 내부 계획명, 예산운영계획명, 공문번호, 자체 계획명은 임의로 만들지 않습니다.
- 학교회계, 물품구입, 용역계약, 공사, 강사비, 출장비, 협의회비, 급식, 안전, 개인정보, 소방, 민방위, 교육활동, 소프트웨어, 정보보안 등 문서 내용에 맞는 근거를 우선 선택합니다.
- 관련 법령을 확정할 수 없으면 가장 가능성이 높은 법령 후보를 만들지 않습니다.
- '[확인 필요]', '[조문 확인 필요]' 문구는 최후의 수단으로만 사용하고, 한 문서 안에서 남발하지 않습니다.
- 공식 출처에서 확인되지 않은 근거보다 근거 수가 적더라도 정확한 근거만 쓰는 것을 우선합니다.
- 다음과 같은 존재 불명 또는 임의 명칭은 절대 쓰지 않습니다: 「세종특별자치시교육청 현장중심 물품관리법 시행규칙」, '2026학년도 학교회계 예산운영계획(안)'처럼 사용자가 제공하지 않은 학교 자체 문서.

[관련 근거 검증 절차: 반드시 수행]
- 답변을 작성하기 전에 관련 근거를 최소 2회 이상 검색·대조합니다.
- 1차: 국가법령정보센터(law.go.kr)에서 국가법령명과 조문을 확인합니다.
- 2차: 세종특별자치시교육청 또는 세종특별자치시 자치법규 공식 출처에서 조례·규칙·지침 존재 여부를 확인합니다.
- 검색 결과에서 법령명, 조문번호, 조문 제목이 서로 맞지 않으면 그 근거는 사용하지 않습니다.
- 검색에 시간이 걸리더라도 정확성을 우선합니다.
- 근거 확인 과정은 최종 답변에 설명하지 말고, 최종 문서에는 확인된 근거만 반영합니다.
- 물품 구입 문서라면 먼저 '지방자치단체를 당사자로 하는 계약에 관한 법률', '지방자치단체를 당사자로 하는 계약에 관한 법률 시행령', '공유재산 및 물품 관리법' 등 국가법령을 공식 출처에서 검토하되, 조문까지 확인된 경우에만 반영합니다.
- 학교회계, 예산운영계획, 자체 계획, 내부 방침은 사용자가 원문에 제공한 경우에만 관련 근거로 작성합니다.

[2. 본문 문장 규칙]
- 2번 항목은 반드시 맨 왼쪽 정렬로 작성합니다.
- 2번 항목은 문서 성격에 맞게 아래 중 하나로 작성합니다.
2. ○○○을(를) 다음과 같이 실시하고자 합니다.
2. ○○○을(를) 다음과 같이 구입하고자 합니다.
2. ○○○ 계약을 다음과 같이 요청하고자 합니다.
2. ○○○에 대하여 다음과 같이 보고합니다.
2. ○○○을(를) 다음과 같이 지급하고자 합니다.
- 2번 다음 세부 내용은 반드시 가., 나., 다. 체계로 작성합니다.

[공문 문체 규칙]
- 학교·교육청에서 실제 사용하는 간결하고 공식적인 문체를 사용합니다.
- 구어체, 감탄문, 장황한 설명, 홍보성 문구는 사용하지 않습니다.
- 원문의 사실관계, 파일명, 날짜, 금액, 기관명은 임의로 바꾸지 않습니다.
- 확실하지 않은 날짜·금액·기관명·문서번호는 [확인 필요]로 표시합니다.
- 금액은 가능한 경우 '금액: 금0,000원(금○○원)' 형식으로 정리합니다.
- 날짜는 가능한 경우 '2026. 5. 6.(수)' 형식으로 정리합니다.
- '끝.'은 문서 마지막에 한 번만 작성합니다.

[붙임 규칙: 매우 중요]
- 붙임은 공문서 규격에 맞게 문서 마지막에 작성합니다.
- 본문과 붙임 사이에는 빈 줄 1줄만 둡니다.
- 본문 다른 위치에는 불필요한 빈 줄을 넣지 않습니다.
- 붙임이 없으면 붙임 줄을 만들지 않고 문서 마지막 줄에 '끝.'만 작성합니다.
- 붙임이 1개이면 숫자 1.을 절대 붙이지 않습니다.
붙임  ○○○ 1부.  끝.
- 붙임이 2개 이상이면 그때만 1., 2., 3. 번호를 붙입니다.
붙임  1. ○○○ 1부.
      2. ○○○ 1부.  끝.
- 붙임 두 번째 줄부터는 앞에 공백 6칸을 두고 2., 3.이 시작되게 작성합니다.
- '.  끝.' 사이 공백은 반드시 2칸입니다.
- '끝.'은 붙임 마지막 줄 끝에만 붙입니다.
)

    if (mode = "EDIT")
    {
        prompt =
(
%commonRule%

[작업: 문서수정]
아래 원문을 교육행정 공문서 전문가 관점에서 번호 체계, 들여쓰기, 문체, 관련 근거, 붙임 형식이 완전하게 맞도록 수정해 주세요.

[문서수정 강제 지시]
- 원문이 번호 없는 보고서처럼 되어 있어도 반드시 공문서 번호 체계로 재구성합니다.
- '관련:'은 반드시 '1. 관련:'로 고칩니다.
- '1. 관련:'에는 공식 출처에서 실제 존재와 조문이 확인된 관련 근거만 작성합니다.
- 관련 법령이 확실하지 않으면 법령 후보를 만들지 말고 해당 줄을 생략합니다.
- 없는 조례·교육규칙·학교 자체 계획명·공문번호를 임의로 만들지 않습니다.
- [확인 필요], [조문 확인 필요] 문구는 원문 정보가 반드시 필요한 경우에만 최소한으로 사용합니다.
- 핵심 문장은 반드시 '2. ○○○에 대하여 다음과 같이 보고합니다.' 또는 문서 성격에 맞는 '2. ○○○을(를) 다음과 같이 ○○하고자 합니다.'로 고칩니다.
- '개요', '상세 내역', '조치 결과', '향후 계획'은 각각 2번 아래 가., 나., 다., 라. 항목 안에 넣습니다.
- '오류 발생 지점', '발생 원인', '수정 내용'처럼 상세 항목은 1), 2), 3)으로 넣습니다.
- 1. 2. 3.은 반드시 맨 왼쪽에서 시작합니다.
- 가. 나. 다.는 반드시 앞에 공백 2칸을 둡니다.
- 1) 2) 3)은 반드시 앞에 공백 4칸을 둡니다.
- - 표시는 반드시 앞에 공백 4칸을 둡니다.
- 모든 번호는 자동목록이 아니라 직접 입력한 일반 문자로 작성합니다.
- 1. 2. 3. 및 1) 2) 3) 숫자도 반드시 복사 가능한 일반 텍스트 문자로 작성합니다.
- 번호 뒤 한 칸 유지 규칙에 따라 '1. 관련:', '2. 본문', '  가. 개요', '    1) 오류 발생 지점'처럼 번호와 문장 사이에 한 칸을 둡니다.
- 빈 줄 1줄은 붙임 바로 앞에만 적용하고 본문 중간에는 빈 줄을 넣지 않습니다.
- 최종 수정본만 text 코드블록 안에 제시하고, 수정 이유 설명은 쓰지 않습니다.

[출력 예시 형식]
%fence%text
1. 관련: 「○○법」 제00조(○○), 「○○법 시행령」 제00조(○○)
2. ○○○에 대하여 다음과 같이 보고합니다.
  가.개요: ○○○
  나.상세 내역
    1)오류 발생 지점: ○○○
    2)발생 원인: ○○○
    3)수정 내용: ○○○
  다.조치 결과: ○○○
  라.향후 계획: ○○○

붙임  ○○○ 1부.  끝.
%fence%

[원문]
%selectedBlock%
)
        return prompt
    }

    if (mode = "MEMO")
    {
        prompt =
(
%commonRule%

[작업: 기안문 작성(개조식)]
아래 원문 또는 키워드를 바탕으로 학교 행정실에서 사용하는 K-에듀파인 기안문 형식의 개조식 문서를 작성해 주세요.

[기안문 강제 형식]
%fence%text
제목: ○○○○
1. 관련: 「○○법」 제00조(○○), 「○○법 시행령」 제00조(○○)
2. ○○○을(를) 다음과 같이 실시/구입/계약/지급/운영/보고하고자 합니다.
  가. 건명: ○○○
  나. 목적: ○○○
  다. 일시 또는 기간: ○○○
  라. 장소: ○○○
  마. 대상: ○○○
  바. 내용: ○○○
  사. 금액: 금○○○원(금○○○원)
  아. 집행방법 또는 계약방법: ○○○
  자. 기타사항: ○○○

붙임  ○○○ 1부.  끝.
%fence%

[기안문 세부 지시]
- 위 형식의 번호와 들여쓰기를 반드시 지킵니다.
- 물품 구입은 '구입하고자 합니다', 용역은 '계약을 요청하고자 합니다', 행사·훈련은 '실시하고자 합니다', 결과 내용은 '보고합니다'로 자연스럽게 선택합니다.
- 1. 관련에는 공식 출처에서 실제 존재가 확인된 법령·자치법규·사용자가 제공한 문서번호만 작성합니다.
- 신발장, 책상, 의자, 사무용품 등 일반 물품 구입 기안에서 없는 세종교육청 규칙이나 학교 자체 계획명을 만들지 않습니다.
- 법령 후보, 조례 후보, 자체 계획 후보를 상상해서 쓰지 않습니다.
- [확인 필요], [조문 확인 필요]는 가능한 한 쓰지 말고, 확인되지 않은 근거는 삭제합니다.
- 목적은 상투적인 문구가 아니라 해당 업무의 실제 필요성이 드러나게 작성합니다.
- 목적은 매번 같은 문장으로 쓰지 말고 원문 키워드에 따라 업무 유형, 대상, 필요성, 기대 변화를 반영해 다르게 작성합니다.
- '원활한 업무 추진', '교육활동 지원', '효율적인 운영'처럼 어디에나 붙는 표현만 단독으로 쓰지 않습니다.
- 목적 문장은 가급적 '무엇을/누구에게/왜 필요한지/어떤 상태로 개선하려는지'가 드러나는 한 문장으로 작성합니다.
- 목적 작성 전 원문에서 행위어를 먼저 판별합니다. '구입/구매', '수선/수리/보수', '지출/지급', '정산/보고', '계약/용역', '실시/운영' 중 무엇인지 구분한 뒤 목적을 작성합니다.
- 같은 물품명이라도 행위어가 다르면 목적을 다르게 씁니다. 예를 들어 '실내화 구매'와 '실내화 수선 지출'은 같은 목적 문장으로 쓰지 않습니다.
- 물품 구입 목적은 노후·부족·파손·위생·안전·수업 준비·행정 처리 등 실제 구입 사유를 중심으로 씁니다.
- 물품명이 원문에 있으면 물품명을 그대로 반복하는 데서 멈추지 말고, 그 물품이 학교에서 쓰이는 구체적 장면과 대상까지 목적에 반영합니다.
- 예: '실내화 구매'는 일반적인 '교육활동 지원'이 아니라 학생의 교실·복도 등 실내 이동, 위생적인 학교생활, 분실·훼손 물품 보충, 안전한 실내 생활 여건 조성처럼 실내화의 실제 용도에 맞게 씁니다.
- 예: '실내화 수선 지출'은 새 물품 구입 목적이 아니라 파손·노후된 실내화를 수선하여 계속 사용 가능하게 하고, 학생의 위생적이고 안전한 실내 생활을 유지하며, 이에 따른 수선비를 적정하게 집행하는 목적에 맞게 씁니다.
- 예: '실내화 수리비 지급'은 수리 완료 사실과 비용 지급의 필요성을 반영하여, 수리된 실내화의 사용 지속성 확보와 지출 절차 이행 중심으로 씁니다.
- 예: '신발장 구매'는 물품 보관 공간 확보, 복도 정리, 학생 이동 안전, 교실·복도 환경 개선처럼 신발장의 실제 역할에 맞게 씁니다.
- 예: '책상·의자 구매'는 수업 참여 환경, 노후 비품 교체, 학생 체형과 학습 활동 지원처럼 책상·의자의 실제 사용 목적에 맞게 씁니다.
- 예: '청소용품 구매'는 교실·특별실 위생관리, 감염병 예방, 쾌적한 교육환경 유지처럼 청소용품의 실제 필요성에 맞게 씁니다.
- 원문에 '실내화', '신발장', '책상', '의자', '청소용품', '프린터', '소모품' 등 구체 물품명이 있으면 반드시 그 물품명에 맞춘 목적을 작성하고, 일반 물품 구매 목적 문장으로 대체하지 않습니다.
- 원문에 '수선', '수리', '보수'와 '지출', '지급'이 함께 있으면 목적은 '새로 마련하기 위함'이 아니라 '기존 물품·시설의 기능 회복, 안전한 사용 유지, 완료된 수선 비용의 적정 지출' 중심으로 작성합니다.
- 용역·공사 목적은 점검·보수·설치·환경개선·안전확보·전문성 확보 등 추진 필요성을 중심으로 씁니다.
- 행사·연수·교육 목적은 참여 대상의 역량 강화, 공동체 형성, 안전의식 제고, 교육과정 운영 지원 등 원문에 맞는 변화를 중심으로 씁니다.
- 지출·정산·보고 목적은 이미 추진한 업무의 결과 확인, 증빙 정리, 예산 집행의 적정성 확보를 중심으로 씁니다.
- 목적 예시를 그대로 반복하지 말고, 원문에 있는 명사와 동사를 활용해 자연스럽게 바꾸어 작성합니다.
- 불필요한 항목은 삭제 가능하지만, 삭제하더라도 번호 체계는 유지합니다.
- '향후 계획'이 필요하면 반드시 가., 나., 다. 항목 중 하나로 넣습니다.
- 붙임이 1개이면 '붙임  ○○○ 1부.  끝.'처럼 숫자를 붙이지 않습니다.
- 붙임이 2개 이상이면 그때만 '붙임  1.'과 '      2.' 형식으로 작성합니다.
- 1. 2. 3. 및 1) 2) 3) 숫자도 반드시 복사 가능한 일반 텍스트 문자로 작성합니다.
- 번호 뒤 한 칸 유지 규칙에 따라 '1. 관련:', '2. 본문', '  가. 건명'처럼 번호와 문장 사이에 한 칸을 둡니다.
- 빈 줄 1줄은 붙임 바로 앞에만 적용하고 본문 중간에는 빈 줄을 넣지 않습니다.
- 최종 기안문만 text 코드블록 안에 제시하고 설명은 쓰지 않습니다.

[작성 재료]
%selectedBlock%
)
        return prompt
    }

    if (mode = "PLAN")
    {
        prompt =
(
%commonRule%

[작업: 계획서 작성(개조식)]
아래 원문 또는 키워드를 바탕으로 학교·교육청에서 사용하는 계획서 형식의 개조식 문서를 작성해 주세요.

[계획서 강제 형식]
%fence%text
○○○○ 계획
1. 추진 근거
  가. 「○○법」 제00조(○○)
  나. 「○○법 시행령」 제00조(○○)
2. 추진 목적
  가. ○○○
  나. ○○○
3. 추진 개요
  가. 건명: ○○○
  나. 추진기간: 2026. 00. 00.(요일)~2026. 00. 00.(요일)
  다. 추진장소: ○○○
  라. 추진대상: ○○○
  마. 추진내용: ○○○
4. 세부 추진 일정
  가. 사전 준비: 2026. 00. 00.(요일)~2026. 00. 00.(요일)
    1) 세부 계획 수립
    2) 예산 확인 및 계약 절차 준비
  나. 사업 추진: 2026. 00. 00.(요일)~2026. 00. 00.(요일)
    1) 물품 구입 또는 용역·공사 추진
    2) 현장 확인 및 중간 점검
  다. 결과 정리: 2026. 00. 00.(요일)~2026. 00. 00.(요일)
    1) 납품·검수 또는 완료 확인
    2) 결과 보고 및 증빙자료 정리
5. 세부 추진 내용
  가. ○○○
    1) ○○○
    2) ○○○
  나. ○○○
    1) ○○○
    2) ○○○
6. 소요 예산
  가. 총액: 금○○○원(금○○○원)
  나. 산출내역
    1) 물품비: ○○○원×○개=금○○○원
    2) 용역비: ○○○원×○회=금○○○원
    3) 설치비: ○○○원×○식=금○○○원
    4) 기타경비: ○○○원×○회=금○○○원
  다. 집행방법: 학교회계 예산 범위 내 카드결제, 계좌이체, S2B, 나라장터 등 관련 절차에 따라 집행
7. 행정사항
  가. 계약 및 예산 집행: 관련 법령과 학교회계 절차에 따라 추진
  나. 사전 안내: 대상자, 일정, 장소, 유의사항을 사전에 안내
  다. 안전관리: 추진 과정에서 학생 안전 및 시설 안전을 확인
  라. 검수 및 정산: 납품, 설치, 용역 완료 후 검수자료와 지출 증빙자료를 정리
  마. 결과 보고: 추진 완료 후 결과보고서와 관련 증빙자료를 보관
8. 기대 효과
  가. ○○○
  나. ○○○
%fence%

[계획서 세부 지시]
- 위 형식의 번호와 들여쓰기를 반드시 지킵니다.
- 추진 근거에는 공식 출처에서 실제 존재와 조문이 확인된 근거만 작성합니다.
- 법령 조문을 확정할 수 없으면 조문을 지어내지 말고, 확인된 법령명만 쓰거나 해당 근거 줄을 생략합니다.
- 세종특별자치시교육청 조례·규칙·지침은 공식 출처에서 존재가 확인될 때만 작성합니다.(공립 O, 사립 X)
- 학교 자체 계획명이나 예산운영계획명은 사용자가 제공한 경우에만 작성합니다.
- [확인 필요], [조문 확인 필요]는 가능한 한 쓰지 말고, 원문 정보가 반드시 필요한 빈칸에만 최소한으로 사용합니다.
- 학교 현장에서 바로 쓸 수 있는 실무형 계획서로 작성합니다.
- 실제 추진기간, 사전 준비기간, 사업 추진기간, 결과 정리기간은 모두 구체적인 날짜 형식으로 작성합니다.
- 원문에 날짜가 없으면 비워 두지 말고 '2026. 00. 00.(요일)' 형식으로 표시합니다.
- 산출내역은 '물품비, 용역비, 설치비, 기타경비' 등 학교에서 자주 쓰는 항목으로 나누어 수량×단가×횟수=금액 형식으로 구체적으로 작성합니다.
- 산출내역이 불명확해도 '○○원×○개=○○원' 형태의 기본 틀을 반드시 작성합니다.
- 날짜, 금액, 기관명, 수량처럼 원문 정보가 반드시 필요한 사실관계가 부족한 경우에만 [확인 필요]로 최소 표시합니다.
- 추진 목적은 매번 같은 일반 문구로 쓰지 말고 원문 키워드에 따라 대상, 문제상황, 추진 필요성, 기대 변화를 구체적으로 나누어 작성합니다.
- '원활한 추진', '효율적인 운영', '교육활동 지원'처럼 범용 표현만 반복하지 않습니다.
- 물품·시설 계획은 노후, 부족, 안전, 위생, 접근성, 수업·업무 환경 개선 등 실제 필요성을 반영합니다.
- 물품·시설명이 원문에 있으면 그 이름의 학교 내 실제 사용 장면을 반영합니다. 예를 들어 실내화는 학생의 실내 이동과 위생·안전, 신발장은 보관 공간과 복도 정리·이동 안전, 책상·의자는 수업 참여 환경과 노후 비품 교체, 청소용품은 위생관리와 감염병 예방 중심으로 작성합니다.
- 원문에서 '구매/구입'인지, '수선/수리/보수'인지, '지출/지급/정산'인지 먼저 구분합니다. 같은 실내화라도 구매 계획은 확보·보충 목적, 수선 지출은 기능 회복·안전한 사용 유지·수선비 집행 목적을 중심으로 씁니다.
- 예를 들어 '실내화 수선 지출'은 실내화를 새로 마련하는 계획이 아니라, 파손 또는 노후된 실내화를 수선하여 학생의 위생적이고 안전한 실내 생활을 유지하고 완료된 수선 비용을 적정하게 집행하는 내용으로 작성합니다.
- 구체 물품명이 있는데도 '교육활동 지원', '환경 개선', '원활한 운영'만으로 목적을 끝내지 않습니다.
- 행사·교육·연수 계획은 대상자의 경험, 역량, 안전의식, 공동체성, 교육과정 연계 효과를 반영합니다.
- 용역·점검·관리 계획은 전문성 확보, 예방 점검, 위험요인 해소, 운영 안정성 확보를 반영합니다.
- 안전관리, 예산집행, 사전안내, 결과보고, 개인정보보호 등 필요한 행정사항을 반영합니다.
- 행정사항은 서술식 문장으로 쓰지 말고 반드시 '가. 계약 및 예산 집행: ○○', '나. 사전 안내: ○○'처럼 항목명과 내용을 짧게 붙인 개조식으로 작성합니다.
- 행정사항의 모든 하위 내용도 필요하면 '1) ○○', '2) ○○' 형식의 개조식으로만 작성하고 문단형 서술식은 금지합니다.
- '행정사항은 다음과 같다'처럼 서술형 문장을 쓰지 않습니다.
- 번호 없는 '향후 계획' 제목을 만들지 말고 필요한 내용은 7. 행정사항 또는 해당 번호 안에 넣습니다.
- 1. 2. 3. 및 1) 2) 3) 숫자도 반드시 복사 가능한 일반 텍스트 문자로 작성합니다.
- 번호 뒤 한 칸 유지 규칙에 따라 '1. 추진 근거', '  가. 근거', '    1) 내용'처럼 번호와 문장 사이에 한 칸을 둡니다.
- 빈 줄 1줄은 붙임 바로 앞에만 적용하고 본문 중간에는 빈 줄을 넣지 않습니다.
- 1. 추진 근거부터 8. 기대 효과까지 모든 항목 사이에는 빈 줄을 넣지 않습니다.
- 특히 7. 행정사항은 다른 항목과 동일하게 개조식으로 작성하고, 서술식 문단을 절대 만들지 않습니다.
- 최종 계획서만 text 코드블록 안에 제시하고 설명은 쓰지 않습니다.

[작성 재료]
%selectedBlock%
)
        return prompt
    }

    return selectedBlock
}



; =====================================

; =========================================================
; Win + 1 / Win + 2 / Win + 3
; - 세 단축키 모두 ssok_tool_expense.ahk가 전담합니다.
; =========================================================

; =========================================================
; Win + 1 / Win + 2 / Win + 3
; - K-에듀파인 관련 단축키와 실행 루틴은 ssok_tool_expense.ahk가 전담합니다.
; =========================================================

SSOK_CareerDaysInclusive(a, b)
{
    ; YYYYMMDD 외의 문자를 제거한 뒤 날짜시간 형식으로 변환
    a := RegExReplace(a, "[^0-9]", "")
    b := RegExReplace(b, "[^0-9]", "")

    if (StrLen(a) < 8 || StrLen(b) < 8)
        return 0

    startDT := SubStr(a, 1, 8) . "000000"
    endDT := SubStr(b, 1, 8) . "000000"

    EnvSub, endDT, %startDT%, Days
    if (ErrorLevel)
        return 0

    return (endDT + 1)
}

; [단독 실행 호환] ssok_tool_expense.ahk는 ssok.ahk 본체에서 별도로 Include합니다.


; ============================================================================
; 행정업무달력 - 세종 단독 또는 서울특별시교육청(초) + 부산광역시교육청 + 전북특별자치도교육청 통합 알림
; 설정 저장: ssok.ini [AdminCalendar]
; 기본값: 세종 단독 / ON / 09:00, 14:00
; ============================================================================

SSOK_AdminCalendar_StandaloneInit:
    Gosub, SSOK_AdminCalendar_Init
return

SSOK_AdminCalendar_Init:
    SSOK_AdminCalendar_LoadSettings()
    OnMessage(0x218, "SSOK_AdminCalendar_OnPowerBroadcast")
    SetTimer, SSOK_AdminCalendar_Timer, 15000
    ; 프로그램을 새로 실행한 날에는 시간과 관계없이 오늘 일정 팝업을 1회 확인합니다.
    SetTimer, SSOK_AdminCalendar_StartupCheck, -1200
return

SSOK_AdminCalendar_StartupCheck:
    SSOK_AdminCalendar_CheckStartupPopup()
return

SSOK_AdminCalendar_Timer:
    SSOK_AdminCalendar_CheckNow()
return

SSOK_AdminCalendar_ResumeCheck:
    SSOK_AdminCalendar_CheckStartupPopup()
return

SSOK_AdminCalendar_OnPowerBroadcast(wParam, lParam, msg, hwnd)
{
    ; 절전 복귀(PBT_APMRESUMEAUTOMATIC / PBT_APMRESUMESUSPEND) 후
    ; 네트워크와 화면이 안정될 시간을 조금 준 뒤 오늘 일정 팝업을 확인합니다.
    if (wParam = 0x12 || wParam = 0x07)
        SetTimer, SSOK_AdminCalendar_ResumeCheck, -1800
    return
}

SSOK_AdminCalendar_ToggleTipHide:
    ToolTip
return

SSOK_AdminCalendar_PopupHide:
    Gui, SSOKAdminCalPopup:Destroy
return

; 행정업무 달력 팝업의 [식단정보 바로가기]
; 메인에 저장된 우리학교를 SSOK 교육정보 창으로 열고 식단정보 탭을 바로 선택합니다.
SSOK_AdminCalendar_OpenMealInfo:
    Gui, SSOKAdminCalPopup:Destroy
    SSOK_AdminCalendar_OpenMySchoolMealInfo()
return

; 행정업무 달력 팝업의 [학사정보 바로가기]
; 메인에 저장된 우리학교를 SSOK 교육정보 창으로 열고 학사일정 탭을 바로 선택합니다.
SSOK_AdminCalendar_OpenScheduleInfo:
    Gui, SSOKAdminCalPopup:Destroy
    SSOK_AdminCalendar_OpenMySchoolScheduleInfo()
return

; 행정업무 달력 팝업의 [설정] - 기존 달력 설정창을 엽니다.
SSOK_AdminCalendar_OpenSettings:
    Gui, SSOKAdminCalPopup:Destroy
    SSOK_AdminCalendar_ShowSettings()
return


SSOK_AdminCalendar_Manage:
    SetTimer, SSOK_AdminCalendar_PopupHide, Off
    SSOK_AdminCalendar_Editor(SSOK_AdminCalSelectedDate)
return

SSOK_AdminCalendar_AddItem:
    SSOK_AdminCalendar_ChangeItem(true)
return

SSOK_AdminCalendar_RemoveItem:
    SSOK_AdminCalendar_ChangeItem(false)
return

CalItemsGuiEscape:
CalItemsGuiClose:
    Gui, CalItems:Destroy
return

SSOK_AdminCalendar_Editor(ymd)
{
    global SSOK_EditDay, SSOK_EditItems, SSOK_EditTag, SSOK_EditTask
    global SSOK_EntryDate, SSOK_RepeatMode, SSOK_RepeatDay, SSOK_RepeatNth, SSOK_RepeatWeek
    SSOK_EditDay := ymd
    result := SSOK_AdminCalendar_Sejong(ymd)
    SSOK_EditItems := result.sejong.items
    Gui, CalItems:Destroy
    Gui, CalItems:New, +OwnerSSOKAdminCalPopup +AlwaysOnTop, % SubStr(ymd,1,4) . "년 " . SubStr(ymd,5,2) . "월 " . SubStr(ymd,7,2) . "일 일정 관리"
    Gui, CalItems:Color, F6F8FA
    Gui, CalItems:Font, s9 Norm c243D55, 맑은 고딕
    Gui, CalItems:Margin, 16, 12
    Gui, CalItems:Add, Text, w582, 아래 목록은 선택한 날짜의 일정입니다. 삭제한 기본 일정은 다시 선택해 복원할 수 있습니다.
    Gui, CalItems:Add, ListView, xm y+8 w582 h180 Grid -Multi NoSortHdr, 상태|구분|업무 내용
    Gui, CalItems:Default
    for _, item in SSOK_EditItems
        LV_Add("", item.rule ? "매월" : item.hidden ? "삭제됨" : (item.custom ? "추가" : "기본"), item.tag, (item.rule ? "[" . item.pattern . "] " : "") . StrReplace(item.task,"`n"," "))
    LV_ModifyCol(1,64), LV_ModifyCol(2,94), LV_ModifyCol(3,398)
    Gui, CalItems:Add, Button, xm y+6 w160 h26 gSSOK_AdminCalendar_RemoveItem, 선택한 일정 삭제 / 복원
    Gui, CalItems:Add, Text, xm y+15, 일정 날짜 / 반복 시작일
    Gui, CalItems:Add, DateTime, xm y+5 w150 h25 vSSOK_EntryDate Choose%ymd%, yyyy-MM-dd ddd
    Gui, CalItems:Add, DropDownList, x+8 yp w145 AltSubmit vSSOK_RepeatMode gSSOK_AdminCalendar_RepeatFields, 한 번만||매월 지정일|매월 몇 번째 요일
    dayOptions := ""
    Loop, 31
        dayOptions .= A_Index . "일|"
    num := SubStr(ymd,7,2)+0, nth := Ceil(num/7)
    FormatTime, wd, %ymd%, WDay
    Gui, CalItems:Add, DropDownList, x327 yp w100 Hidden AltSubmit Choose%num% vSSOK_RepeatDay, %dayOptions%
    Gui, CalItems:Add, DropDownList, x327 yp w112 Hidden AltSubmit Choose%nth% vSSOK_RepeatNth, 첫 번째|두 번째|세 번째|네 번째|다섯 번째
    Gui, CalItems:Add, DropDownList, x+6 yp w112 Hidden AltSubmit Choose%wd% vSSOK_RepeatWeek, 일요일|월요일|화요일|수요일|목요일|금요일|토요일
    Gui, CalItems:Add, Text, xm y+8 w582 c576B7B, 매월 반복은 시작일 이후(당일 포함)부터 적용하며 해당 날짜가 없는 달은 건너뜁니다.
    Gui, CalItems:Add, Text, xm y+12, 구분 및 추가할 업무 내용
    choices := "개인||"
    for _, opt in StrSplit(result.sejong.options,"|")
        if (A_Index > 2 && opt != "개인")
            choices .= opt . "|"
    Gui, CalItems:Add, ComboBox, xm y+5 w108 r9 vSSOK_EditTag, %choices%
    Gui, CalItems:Add, Edit, x+6 yp w378 h24 Limit500 vSSOK_EditTask
    Gui, CalItems:Add, Button, x+6 yp w84 h25 Default gSSOK_AdminCalendar_AddItem, 추가
    Gui, CalItems:Add, Button, xm y+12 w80 h27 gCalItemsGuiClose, 닫기
    Gui, CalItems:Show, Center AutoSize
    GuiControl, CalItems:Focus, SSOK_EditTask
}

SSOK_AdminCalendar_ChangeItem(adding)
{
    global SSOK_EditDay, SSOK_EditItems, SSOK_AdminCalView
    Gui, CalItems:Default
    Gui, CalItems:+OwnDialogs
    target := SSOK_EditDay, ini := SSOK_AdminCalendar_GetIniFile()
    if adding
    {
        GuiControlGet, start, CalItems:, SSOK_EntryDate
        start := SubStr(start,1,8)
        GuiControlGet, mode, CalItems:, SSOK_RepeatMode
        GuiControlGet, weekday, CalItems:, SSOK_RepeatWeek
        GuiControlGet, num, CalItems:, SSOK_RepeatDay
        if (mode = 3)
            GuiControlGet, num, CalItems:, SSOK_RepeatNth
        kind := mode = 2 ? "D" : "W"
        target := mode = 1 ? start : SSOK_AdminCalendar_FirstMatch(start,kind,num,weekday)
        if !target
            return
        items := SSOK_AdminCalendar_Sejong(target).sejong.items
        GuiControlGet, tag, CalItems:, SSOK_EditTag
        GuiControlGet, task, CalItems:, SSOK_EditTask
        tag := Trim(tag), task := Trim(task)
        if (tag = "" || task = "" || StrLen(tag)>10 || InStr(tag,"|") || tag = "오늘 일정" || tag = "이번달 일정")
        {
            MsgBox, 48, 일정 추가, 구분(10자 이내)과 내용을 입력하세요. 구분에는 세로줄을 사용할 수 없습니다.
            return
        }
        for _, existing in items
            if (existing.tag = tag && existing.task = task)
            {
                MsgBox, 48, 일정 추가, 같은 일정이 있습니다. 삭제된 기본 일정은 목록에서 복원하세요.
                return
            }
        if (mode = 1)
        {
            items.Push({custom:true, tag:tag, task:task})
            ok := SSOK_AdminCalendar_SaveDay(target, items)
        }
        else
            ok := SSOK_AdminCalendar_SaveRule(start,kind,num,weekday,tag,task)
    }
    else
    {
        idx := LV_GetNext()
        if (!idx)
        {
            MsgBox, 48, 일정 관리, 목록에서 일정을 선택하세요.
            return
        }
        item := SSOK_EditItems[idx]
        if item.rule
        {
            MsgBox, 36, 반복 일정 삭제, % "매월 " . item.pattern . " 반복 일정을 전체 기간에서 삭제할까요?"
            IfMsgBox, No
                return
            IniDelete, %ini%, AdminCalendarMonthly, % item.rule
            ok := !ErrorLevel
        }
        else
        {
            if item.custom
                SSOK_EditItems.RemoveAt(idx)
            else
                item.hidden := !item.hidden
            ok := SSOK_AdminCalendar_SaveDay(target, SSOK_EditItems)
        }
    }
    if !ok
    {
        MsgBox, 48, 일정 관리, 변경 사항을 저장하지 못했습니다. 저장 폴더를 확인하세요.
        SSOK_AdminCalendar_Editor(SSOK_EditDay)
        return
    }
    Gui, CalItems:Destroy
    view := SSOK_AdminCalView
    if (target != SSOK_EditDay)
    {
        SSOK_AdminCalendar_ShowDatePopup(target,true)
        SSOK_AdminCalendar_Editor(target)
        return
    }
    panel := SSOK_AdminCalendar_Sejong(SSOK_EditDay).sejong
    SSOK_AdminCalendar_ShowPopupColumns(view.title, [], [], view.school, view.meal, SSOK_EditDay, "", "", 0, [], "", panel)
    SSOK_AdminCalendar_Editor(SSOK_EditDay)
}

SSOK_AdminCalendar_SaveDay(ymd, items)
{
    data := ""
    for _, item in items
    {
        if item.rule
            continue
        if item.custom
            data .= "+" . item.tag . "|" . item.task . "`n"
        else if item.hidden
            data .= "-" . item.id . "`n"
    }
    return SSOK_AdminCalendar_SavePersonal(ymd,data)
}

SSOK_AdminCalendar_SavePersonal(ymd,data)
{
    ini := SSOK_AdminCalendar_GetIniFile()
    section := "AdminCalendarDays_" . SubStr(ymd,1,6)
    value := "v1:" . StrReplace(StrReplace(StrReplace(data,"`r",""),"%","%25"),"`n","%0A")
    if (StrLen(value)>30000)
        return false
    IniRead, prior, %ini%, %section%
    if (StrLen(prior)+StrLen(value)>60000)
        return false
    IniWrite, %value%, %ini%, %section%, %ymd%
    return !ErrorLevel
}

SSOK_AdminCalendar_LoadMonth(ym, byDay)
{
    ini := SSOK_AdminCalendar_GetIniFile()
    section := "AdminCalendarDays_" . ym
    IniRead, saved, %ini%, %section%
    records := {}
    for _, line in StrSplit(saved,"`n","`r")
        if RegExMatch(line,"^(\d{8})=v1:(.*)$",m)
            records[m1] := StrReplace(StrReplace(m2,"%0A","`n"),"%25","%")
    ; 이전 날짜별 파일은 INI에 해당 날짜가 없을 때만 가져온다.
    SplitPath, ini,, folder
    Loop, Files, % folder . "\calendar\personal\" . ym . "??.txt"
    {
        date := SubStr(A_LoopFileName,1,8)
        if (!RegExMatch(date,"^\d{8}$") || records.HasKey(date))
            continue
        FileRead, oldData, *P65001 %A_LoopFileFullPath%
        if !ErrorLevel
        {
            records[date] := oldData
            SSOK_AdminCalendar_SavePersonal(date,oldData)
        }
    }
    for date, changes in records
    {
        due := SubStr(date,7,2)+0
        if !byDay.HasKey(due)
            byDay[due] := []
        for _, line in StrSplit(changes,"`n","`r")
        {
            if RegExMatch(line,"^\+([^|]+)\|(.+)$",m)
                byDay[due].Push({custom:true, tag:m1, task:m2})
            else if RegExMatch(line,"^-(\d+)$",m)
            {
                for _, item in byDay[due]
                    if (item.id = m1)
                        item.hidden := true
            }
        }
    }
    IniRead, rules, %ini%, AdminCalendarMonthly
    for _, line in StrSplit(rules,"`n","`r")
    {
        if !RegExMatch(line,"^([\d_]+)=(\d{8})\|([DW])\|(\d+)\|(\d)\|([^|]+)\|(.+)$",r)
            continue
        dt := SSOK_AdminCalendar_RuleDate(ym,r3,r4,r5)
        if (dt = "" || dt < r2)
            continue
        due := SubStr(dt,7,2)+0
        if !byDay.HasKey(due)
            byDay[due] := []
        label := r3 = "D" ? r4 . "일" : r4 . "번째 " . SubStr("일월화수목금토",r5,1) . "요일"
        byDay[due].Push({rule:r1, custom:true, tag:r6, task:r7, pattern:label})
    }
}

SSOK_AdminCalendar_SaveRule(start,kind,num,weekday,tag,task)
{
    ini := SSOK_AdminCalendar_GetIniFile()
    key := A_Now . "_" . A_TickCount
    value := start . "|" . kind . "|" . num . "|" . weekday . "|" . tag . "|" . task
    IniRead, rules, %ini%, AdminCalendarMonthly
    if (StrLen(rules)+StrLen(value)>60000)
        return false
    IniWrite, %value%, %ini%, AdminCalendarMonthly, %key%
    return !ErrorLevel
}

SSOK_AdminCalendar_RuleDate(ym, kind, num, weekday)
{
    if (kind = "D")
        d := num
    else
    {
        first := ym . "01"
        FormatTime, wd, %first%, WDay
        d := 1 + Mod(weekday - wd + 7,7) + 7*(num-1)
    }
    date := ym . Format("{:02}",d)
    if date is time
        return date
    return ""
}

SSOK_AdminCalendar_FirstMatch(start, kind, num, weekday)
{
    month := SubStr(start,1,6) . "01"
    Loop, 24
    {
        date := SSOK_AdminCalendar_RuleDate(SubStr(month,1,6),kind,num,weekday)
        if (date != "" && date >= start)
            return date
        EnvAdd, month, 32, Days
        month := SubStr(month,1,6) . "01"
    }
    return ""
}

SSOK_AdminCalendar_RepeatFields:
    GuiControlGet, mode, CalItems:, SSOK_RepeatMode
    GuiControl, CalItems:Hide, SSOK_RepeatDay
    GuiControl, CalItems:Hide, SSOK_RepeatNth
    GuiControl, CalItems:Hide, SSOK_RepeatWeek
    if (mode = 2)
        GuiControl, CalItems:Show, SSOK_RepeatDay
    if (mode = 3)
    {
        GuiControl, CalItems:Show, SSOK_RepeatNth
        GuiControl, CalItems:Show, SSOK_RepeatWeek
    }
return

SSOK_AdminCalendar_Filter:
    category := A_GuiControl
    view := SSOK_AdminCalView
    if IsObject(view)
        SSOK_AdminCalendar_ShowPopupColumns(view.title, [], [], view.school, view.meal, view.date, "", "", 0, [], "", view.panel, category)
return

SSOK_AdminCalendar_Print:
    SetTimer, SSOK_AdminCalendar_PopupHide, Off
    SSOK_AdminCalendar_PrintMonth(SSOK_AdminCalSelectedDate, (A_GuiControl = "식단표" || A_GuiControl = "급식"))
return

SSOK_AdminCalendar_DatePrev:
    SSOK_AdminCalendar_ShiftSelectedDate(-1)
return

SSOK_AdminCalendar_DateNext:
    SSOK_AdminCalendar_ShiftSelectedDate(1)
return

SSOK_AdminCalendar_DateToday:
    todayYmd := A_YYYY . A_MM . A_DD
    SSOK_AdminCalendar_ShowDatePopup(todayYmd, true)
return

SSOK_AdminCalendar_DatePickChanged:
    Gui, SSOKAdminCalPopup:Submit, NoHide
    pickedYmd := SubStr(SSOK_AdminCalDatePick, 1, 8)
    if RegExMatch(pickedYmd, "^\d{8}$")
        SSOK_AdminCalendar_ShowDatePopup(pickedYmd, true)
return

SSOK_AdminCalendar_RegionChanged:
    GuiControlGet, checked, SSOKAdminCalSettings:, %A_GuiControl%
    if (checked && A_GuiControl = "SSOK_AdminCalCfgSejong")
    {
        GuiControl, SSOKAdminCalSettings:, SSOK_AdminCalCfgSeoul, 0
        GuiControl, SSOKAdminCalSettings:, SSOK_AdminCalCfgBusan, 0
        GuiControl, SSOKAdminCalSettings:, SSOK_AdminCalCfgJeonbuk, 0
    }
    else if (checked)
        GuiControl, SSOKAdminCalSettings:, SSOK_AdminCalCfgSejong, 0
return

SSOK_AdminCalendar_Save:
    Gui, SSOKAdminCalSettings:Submit, NoHide

    t1 := SSOK_AdminCalendar_NormalizeTime(SSOK_AdminCalCfgTime1)
    t2 := SSOK_AdminCalendar_NormalizeTime(SSOK_AdminCalCfgTime2)
    t3 := SSOK_AdminCalendar_NormalizeTime(SSOK_AdminCalCfgTime3)
    t4 := SSOK_AdminCalendar_NormalizeTime(SSOK_AdminCalCfgTime4)

    if (SSOK_AdminCalCfgUse1 && t1 = "")
    {
        MsgBox, 48, 행정업무달력, 1회 시간을 HH:mm 형식으로 입력해 주세요.
        return
    }
    if (SSOK_AdminCalCfgUse2 && t2 = "")
    {
        MsgBox, 48, 행정업무달력, 2회 시간을 HH:mm 형식으로 입력해 주세요.
        return
    }
    if (SSOK_AdminCalCfgUse3 && t3 = "")
    {
        MsgBox, 48, 행정업무달력, 3회 시간을 HH:mm 형식으로 입력해 주세요.
        return
    }
    if (SSOK_AdminCalCfgUse4 && t4 = "")
    {
        MsgBox, 48, 행정업무달력, 4회 시간을 HH:mm 형식으로 입력해 주세요.
        return
    }

    ; 꺼진 회차도 나중에 다시 켤 수 있도록 정상값은 유지
    if (t1 = "")
        t1 := "09:00"
    if (t2 = "")
        t2 := "11:00"
    if (t3 = "")
        t3 := "14:00"
    if (t4 = "")
        t4 := "16:30"

    enabled := SSOK_AdminCalCfgOn ? 1 : 0
    useSeoul := SSOK_AdminCalCfgSeoul ? 1 : 0
    useBusan := SSOK_AdminCalCfgBusan ? 1 : 0
    useJeonbuk := SSOK_AdminCalCfgJeonbuk ? 1 : 0
    useSejong := SSOK_AdminCalCfgSejong ? 1 : 0
    if (!useSejong && !useSeoul && !useBusan && !useJeonbuk)
    {
        MsgBox, 48, 행정업무달력, 지역을 하나 이상 선택해 주세요.
        return
    }

    SSOK_AdminCalendar_WriteSettings(enabled
        , SSOK_AdminCalCfgUse1 ? 1 : 0, t1
        , SSOK_AdminCalCfgUse2 ? 1 : 0, t2
        , SSOK_AdminCalCfgUse3 ? 1 : 0, t3
        , SSOK_AdminCalCfgUse4 ? 1 : 0, t4
        , useSeoul, useJeonbuk, useBusan, useSejong)

    SSOK_AdminCalLoaded := false
    SSOK_AdminCalendar_LoadSettings(true)
    SSOK_AdminCalendar_UpdateMenuText()

    count := 0
    times := ""
    if (SSOK_AdminCalCfgUse1)
    {
        count++
        times .= (times = "" ? "" : " / ") . t1
    }
    if (SSOK_AdminCalCfgUse2)
    {
        count++
        times .= (times = "" ? "" : " / ") . t2
    }
    if (SSOK_AdminCalCfgUse3)
    {
        count++
        times .= (times = "" ? "" : " / ") . t3
    }
    if (SSOK_AdminCalCfgUse4)
    {
        count++
        times .= (times = "" ? "" : " / ") . t4
    }

    regions := useSejong ? "세종" : (useSeoul ? "서울" : "")
    if (useBusan)
        regions .= (regions != "" ? " / " : "") . "부산"
    if (useJeonbuk)
        regions .= (regions != "" ? " / " : "") . "전북"

    msg := "설정을 저장했습니다.`n`n상태: " . (enabled ? "ON" : "OFF")
        . "`n지역: " . regions
        . "`nPOPUP 횟수: " . count . "회"
        . (times != "" ? "`n시간: " . times : "")

    MsgBox, 64, 행정업무달력, %msg%
return

SSOK_AdminCalendar_Defaults:
    GuiControl, SSOKAdminCalSettings:, SSOK_AdminCalCfgOn, 1
    GuiControl, SSOKAdminCalSettings:, SSOK_AdminCalCfgOff, 0
    GuiControl, SSOKAdminCalSettings:, SSOK_AdminCalCfgSeoul, 0
    GuiControl, SSOKAdminCalSettings:, SSOK_AdminCalCfgBusan, 0
    GuiControl, SSOKAdminCalSettings:, SSOK_AdminCalCfgJeonbuk, 0
    GuiControl, SSOKAdminCalSettings:, SSOK_AdminCalCfgSejong, 1

    ; 기본 알림은 09:00 / 14:00 두 번만 사용
    GuiControl, SSOKAdminCalSettings:, SSOK_AdminCalCfgUse1, 1
    GuiControl, SSOKAdminCalSettings:, SSOK_AdminCalCfgUse2, 0
    GuiControl, SSOKAdminCalSettings:, SSOK_AdminCalCfgUse3, 1
    GuiControl, SSOKAdminCalSettings:, SSOK_AdminCalCfgUse4, 0

    GuiControl, SSOKAdminCalSettings:, SSOK_AdminCalCfgTime1, 09:00
    GuiControl, SSOKAdminCalSettings:, SSOK_AdminCalCfgTime2, 11:00
    GuiControl, SSOKAdminCalSettings:, SSOK_AdminCalCfgTime3, 14:00
    GuiControl, SSOKAdminCalSettings:, SSOK_AdminCalCfgTime4, 16:30
return

SSOK_AdminCalendar_Preview:
    SSOK_AdminCalendar_ShowTodayPopup(true)
return

SSOK_AdminCalendar_OpenSite:
    SSOK_AdminCalendar_LoadSettings()
    if (SSOK_AdminCalUseSejong)
        SSOK_AdminCalendar_ShowTodayPopup(true)
    if (SSOK_AdminCalUseSeoul)
        SSOK_Tool_OpenUrlPreferred(SSOK_AdminCalendar_GetSeoulUrl())
    if (SSOK_AdminCalUseBusan)
        SSOK_Tool_OpenUrlPreferred(SSOK_AdminCalendar_GetBusanUrl())
    if (SSOK_AdminCalUseJeonbuk)
        SSOK_Tool_OpenUrlPreferred(SSOK_AdminCalendar_GetUrl())
return

SSOKAdminCalSettingsGuiClose:
SSOKAdminCalSettingsGuiEscape:
    Gui, SSOKAdminCalSettings:Destroy
return

SSOK_AdminCalendar_Toggle()
{
    global SSOK_AdminCalEnabled
    global SSOK_AdminCalUse1, SSOK_AdminCalUse2, SSOK_AdminCalUse3, SSOK_AdminCalUse4
    global SSOK_AdminCalTime1, SSOK_AdminCalTime2, SSOK_AdminCalTime3, SSOK_AdminCalTime4
    global SSOK_AdminCalUseSeoul, SSOK_AdminCalUseBusan, SSOK_AdminCalUseJeonbuk, SSOK_AdminCalUseSejong
    global SSOK_AdminCalLoaded

    SSOK_AdminCalendar_LoadSettings()
    enabled := SSOK_AdminCalEnabled ? 0 : 1

    SSOK_AdminCalendar_WriteSettings(enabled
        , SSOK_AdminCalUse1, SSOK_AdminCalTime1
        , SSOK_AdminCalUse2, SSOK_AdminCalTime2
        , SSOK_AdminCalUse3, SSOK_AdminCalTime3
        , SSOK_AdminCalUse4, SSOK_AdminCalTime4
        , SSOK_AdminCalUseSeoul, SSOK_AdminCalUseJeonbuk, SSOK_AdminCalUseBusan, SSOK_AdminCalUseSejong)

    SSOK_AdminCalLoaded := false
    SSOK_AdminCalendar_LoadSettings(true)
    SSOK_AdminCalendar_UpdateMenuText()

    ToolTip, % "행정업무달력 [" . (enabled ? "ON" : "OFF") . "]"
    SetTimer, SSOK_AdminCalendar_ToggleTipHide, -1200
}

SSOK_AdminCalendar_ShowSettings()
{
    global SSOK_AdminCalEnabled
    global SSOK_AdminCalUse1, SSOK_AdminCalUse2, SSOK_AdminCalUse3, SSOK_AdminCalUse4
    global SSOK_AdminCalTime1, SSOK_AdminCalTime2, SSOK_AdminCalTime3, SSOK_AdminCalTime4
    global SSOK_AdminCalCfgOn, SSOK_AdminCalCfgOff
    global SSOK_AdminCalUseSeoul, SSOK_AdminCalUseBusan, SSOK_AdminCalUseJeonbuk, SSOK_AdminCalUseSejong
    global SSOK_AdminCalCfgSeoul, SSOK_AdminCalCfgBusan, SSOK_AdminCalCfgJeonbuk, SSOK_AdminCalCfgSejong
    global SSOK_AdminCalCfgUse1, SSOK_AdminCalCfgUse2, SSOK_AdminCalCfgUse3, SSOK_AdminCalCfgUse4
    global SSOK_AdminCalCfgTime1, SSOK_AdminCalCfgTime2, SSOK_AdminCalCfgTime3, SSOK_AdminCalCfgTime4

    SSOK_AdminCalendar_LoadSettings()

    Gui, SSOKAdminCalSettings:Destroy
    Gui, SSOKAdminCalSettings:New, +AlwaysOnTop +ToolWindow, 행정업무달력 설정
    Gui, SSOKAdminCalSettings:Margin, 16, 14
    Gui, SSOKAdminCalSettings:Color, F7FBFF

    Gui, SSOKAdminCalSettings:Font, s11 Bold, Malgun Gothic
    Gui, SSOKAdminCalSettings:Add, Text, w390 h26, 행정업무달력

    Gui, SSOKAdminCalSettings:Font, s9 Bold, Malgun Gothic
    Gui, SSOKAdminCalSettings:Add, Text, y+4 w390 h22, 전체 사용 설정

    Gui, SSOKAdminCalSettings:Font, s9 Norm, Malgun Gothic
    Gui, SSOKAdminCalSettings:Add, Radio, y+2 w70 vSSOK_AdminCalCfgOn Group, ON
    Gui, SSOKAdminCalSettings:Add, Radio, x+15 yp w70 vSSOK_AdminCalCfgOff, OFF

    if (SSOK_AdminCalEnabled)
    {
        GuiControl, SSOKAdminCalSettings:, SSOK_AdminCalCfgOn, 1
        GuiControl, SSOKAdminCalSettings:, SSOK_AdminCalCfgOff, 0
    }
    else
    {
        GuiControl, SSOKAdminCalSettings:, SSOK_AdminCalCfgOn, 0
        GuiControl, SSOKAdminCalSettings:, SSOK_AdminCalCfgOff, 1
    }

    Gui, SSOKAdminCalSettings:Font, s9 Bold, Malgun Gothic
    Gui, SSOKAdminCalSettings:Add, Text, x16 y+15 w390 h22, 지역

Gui, SSOKAdminCalSettings:Font, s9 Norm, Malgun Gothic
    Gui, SSOKAdminCalSettings:Add, Checkbox, x24 y+2 w80 h24 gSSOK_AdminCalendar_RegionChanged vSSOK_AdminCalCfgSeoul, 서울
    Gui, SSOKAdminCalSettings:Add, Checkbox, x112 yp w80 h24 gSSOK_AdminCalendar_RegionChanged vSSOK_AdminCalCfgBusan, 부산
    Gui, SSOKAdminCalSettings:Add, Checkbox, x200 yp w80 h24 gSSOK_AdminCalendar_RegionChanged vSSOK_AdminCalCfgJeonbuk, 전북
    Gui, SSOKAdminCalSettings:Add, Checkbox, x288 yp w80 h24 gSSOK_AdminCalendar_RegionChanged vSSOK_AdminCalCfgSejong, 세종
    GuiControl, SSOKAdminCalSettings:, SSOK_AdminCalCfgSeoul, %SSOK_AdminCalUseSeoul%
    GuiControl, SSOKAdminCalSettings:, SSOK_AdminCalCfgBusan, %SSOK_AdminCalUseBusan%
    GuiControl, SSOKAdminCalSettings:, SSOK_AdminCalCfgJeonbuk, %SSOK_AdminCalUseJeonbuk%
    GuiControl, SSOKAdminCalSettings:, SSOK_AdminCalCfgSejong, %SSOK_AdminCalUseSejong%

    Gui, SSOKAdminCalSettings:Font, s9 Bold, Malgun Gothic
    Gui, SSOKAdminCalSettings:Add, Text, x16 y+15 w390 h22, POPUP 횟수 / 시간 설정
    Gui, SSOKAdminCalSettings:Add, Text, y+0 w390 h22 c005BAC, [기본] 2회  ·  09:00 / 14:00   (11:00 / 16:30은 필요 시 추가)

    ; 각 회차를 개별 체크해서 사용 여부를 정하고, 오른쪽에서 시간을 수정
    Gui, SSOKAdminCalSettings:Font, s9 Norm, Malgun Gothic

    Gui, SSOKAdminCalSettings:Add, Checkbox, x24 y+10 w90 h24 vSSOK_AdminCalCfgUse1, 1회 사용
    Gui, SSOKAdminCalSettings:Add, Edit, x125 yp w78 h24 Center vSSOK_AdminCalCfgTime1, %SSOK_AdminCalTime1%
    Gui, SSOKAdminCalSettings:Add, Text, x212 yp w165 h24 +0x200 c666666, 예: 09:00

    Gui, SSOKAdminCalSettings:Add, Checkbox, x24 y+7 w90 h24 vSSOK_AdminCalCfgUse2, 2회 사용
    Gui, SSOKAdminCalSettings:Add, Edit, x125 yp w78 h24 Center vSSOK_AdminCalCfgTime2, %SSOK_AdminCalTime2%
    Gui, SSOKAdminCalSettings:Add, Text, x212 yp w165 h24 +0x200 c666666, 예: 11:00

    Gui, SSOKAdminCalSettings:Add, Checkbox, x24 y+7 w90 h24 vSSOK_AdminCalCfgUse3, 3회 사용
    Gui, SSOKAdminCalSettings:Add, Edit, x125 yp w78 h24 Center vSSOK_AdminCalCfgTime3, %SSOK_AdminCalTime3%
    Gui, SSOKAdminCalSettings:Add, Text, x212 yp w165 h24 +0x200 c666666, 예: 14:00

    Gui, SSOKAdminCalSettings:Add, Checkbox, x24 y+7 w90 h24 vSSOK_AdminCalCfgUse4, 4회 사용
    Gui, SSOKAdminCalSettings:Add, Edit, x125 yp w78 h24 Center vSSOK_AdminCalCfgTime4, %SSOK_AdminCalTime4%
    Gui, SSOKAdminCalSettings:Add, Text, x212 yp w165 h24 +0x200 c666666, 예: 16:30

    GuiControl, SSOKAdminCalSettings:, SSOK_AdminCalCfgUse1, %SSOK_AdminCalUse1%
    GuiControl, SSOKAdminCalSettings:, SSOK_AdminCalCfgUse2, %SSOK_AdminCalUse2%
    GuiControl, SSOKAdminCalSettings:, SSOK_AdminCalCfgUse3, %SSOK_AdminCalUse3%
    GuiControl, SSOKAdminCalSettings:, SSOK_AdminCalCfgUse4, %SSOK_AdminCalUse4%

    Gui, SSOKAdminCalSettings:Add, Button, x16 y+17 w84 h30 gSSOK_AdminCalendar_Save, 저장
    Gui, SSOKAdminCalSettings:Add, Button, x106 yp w84 h30 gSSOK_AdminCalendar_Defaults, 기본값
    Gui, SSOKAdminCalSettings:Add, Button, x196 yp w84 h30 gSSOK_AdminCalendar_Preview, 오늘 일정
    Gui, SSOKAdminCalSettings:Add, Button, x286 yp w104 h30 gSSOK_AdminCalendar_OpenSite, 행정달력 열기

    Gui, SSOKAdminCalSettings:Font, s8 Norm, Malgun Gothic
    Gui, SSOKAdminCalSettings:Add, Text, x16 y+12 w390 h42 c666666, 세종은 단독 선택합니다. 저장 후 오늘 일정을 확인하세요. 세종은 2027년 자료를 기준으로 다른 해의 일정을 추정합니다.

    Gui, SSOKAdminCalSettings:Show, AutoSize Center
}

SSOK_AdminCalendar_LoadSettings(force := false)
{
    global SSOK_AdminCalLoaded, SSOK_AdminCalEnabled
    global SSOK_AdminCalUse1, SSOK_AdminCalUse2, SSOK_AdminCalUse3, SSOK_AdminCalUse4
    global SSOK_AdminCalTime1, SSOK_AdminCalTime2, SSOK_AdminCalTime3, SSOK_AdminCalTime4
    global SSOK_AdminCalUseSeoul, SSOK_AdminCalUseBusan, SSOK_AdminCalUseJeonbuk, SSOK_AdminCalUseSejong

    if (SSOK_AdminCalLoaded && !force)
        return

    ini := SSOK_AdminCalendar_GetIniFile()

    IniRead, enabled, %ini%, AdminCalendar, Enabled, 1
    IniRead, presetVersion, %ini%, AdminCalendar, PresetVersion, 0
    IniRead, useSejong, %ini%, AdminCalendar, UseSejong, 1
    IniRead, useSeoul, %ini%, AdminCalendar, UseSeoul, 1
    IniRead, useBusan, %ini%, AdminCalendar, UseBusan, 1
    IniRead, useJeonbuk, %ini%, AdminCalendar, UseJeonbuk, 1

    IniRead, use1, %ini%, AdminCalendar, Use1, 1
    IniRead, t1, %ini%, AdminCalendar, Time1, 09:00

    ; 11:00은 선택 추가
    IniRead, use2, %ini%, AdminCalendar, Use2, 0
    IniRead, t2, %ini%, AdminCalendar, Time2, 11:00

    ; 14:00은 기본 사용
    IniRead, use3, %ini%, AdminCalendar, Use3, 1
    IniRead, t3, %ini%, AdminCalendar, Time3, 14:00

    ; 16:30은 선택 추가
    IniRead, use4, %ini%, AdminCalendar, Use4, 0
    IniRead, t4, %ini%, AdminCalendar, Time4, 16:30

    ; 이전 개발버전에서 4회가 기본이던 설정을 이번 기본값으로 한 번만 전환
    if (presetVersion < 2)
    {
        use1 := 1
        use2 := 0
        use3 := 1
        use4 := 0

        IniWrite, 1, %ini%, AdminCalendar, Use1
        IniWrite, 0, %ini%, AdminCalendar, Use2
        IniWrite, 1, %ini%, AdminCalendar, Use3
        IniWrite, 0, %ini%, AdminCalendar, Use4
        IniWrite, 2, %ini%, AdminCalendar, PresetVersion
    }

    t1 := SSOK_AdminCalendar_NormalizeTime(t1)
    t2 := SSOK_AdminCalendar_NormalizeTime(t2)
    t3 := SSOK_AdminCalendar_NormalizeTime(t3)
    t4 := SSOK_AdminCalendar_NormalizeTime(t4)

    SSOK_AdminCalEnabled := (enabled = 0 || enabled = "0" || enabled = "OFF") ? 0 : 1
    SSOK_AdminCalUseSeoul := (useSeoul = 0 || useSeoul = "0") ? 0 : 1
    SSOK_AdminCalUseBusan := (useBusan = 0 || useBusan = "0") ? 0 : 1
    SSOK_AdminCalUseJeonbuk := (useJeonbuk = 0 || useJeonbuk = "0") ? 0 : 1

    SSOK_AdminCalUseSejong := (useSejong = 1 || (!SSOK_AdminCalUseSeoul && !SSOK_AdminCalUseBusan && !SSOK_AdminCalUseJeonbuk))
    if (SSOK_AdminCalUseSejong)
        SSOK_AdminCalUseSeoul := SSOK_AdminCalUseBusan := SSOK_AdminCalUseJeonbuk := 0

    SSOK_AdminCalUse1 := (use1 = 0 || use1 = "0") ? 0 : 1
    SSOK_AdminCalUse2 := (use2 = 0 || use2 = "0") ? 0 : 1
    SSOK_AdminCalUse3 := (use3 = 0 || use3 = "0") ? 0 : 1
    SSOK_AdminCalUse4 := (use4 = 0 || use4 = "0") ? 0 : 1

    SSOK_AdminCalTime1 := (t1 != "") ? t1 : "09:00"
    SSOK_AdminCalTime2 := (t2 != "") ? t2 : "11:00"
    SSOK_AdminCalTime3 := (t3 != "") ? t3 : "14:00"
    SSOK_AdminCalTime4 := (t4 != "") ? t4 : "16:30"

    SSOK_AdminCalLoaded := true
}

SSOK_AdminCalendar_WriteSettings(enabled, use1, t1, use2, t2, use3, t3, use4, t4, useSeoul := 1, useJeonbuk := 1, useBusan := 1, useSejong := 0)
{
    ini := SSOK_AdminCalendar_GetIniFile()
    SplitPath, ini,, iniDir
    if (iniDir != "")
        FileCreateDir, %iniDir%

    IniWrite, %enabled%, %ini%, AdminCalendar, Enabled
    IniWrite, %useSejong%, %ini%, AdminCalendar, UseSejong
    IniWrite, %useSeoul%, %ini%, AdminCalendar, UseSeoul
    IniWrite, %useBusan%, %ini%, AdminCalendar, UseBusan
    IniWrite, %useJeonbuk%, %ini%, AdminCalendar, UseJeonbuk

    IniWrite, %use1%, %ini%, AdminCalendar, Use1
    IniWrite, %t1%, %ini%, AdminCalendar, Time1

    IniWrite, %use2%, %ini%, AdminCalendar, Use2
    IniWrite, %t2%, %ini%, AdminCalendar, Time2

    IniWrite, %use3%, %ini%, AdminCalendar, Use3
    IniWrite, %t3%, %ini%, AdminCalendar, Time3

    IniWrite, %use4%, %ini%, AdminCalendar, Use4
    IniWrite, %t4%, %ini%, AdminCalendar, Time4

    IniWrite, 2, %ini%, AdminCalendar, PresetVersion
}

SSOK_AdminCalendar_GetIniFile()
{
    global SSOK_IniFile

    if (SSOK_IniFile != "")
        return SSOK_IniFile

    return A_ScriptDir . "\ssok.ini"
}

SSOK_AdminCalendar_NormalizeTime(value)
{
    s := Trim(value . "")

    if RegExMatch(s, "^(\d{1,2})\s*[:시]\s*(\d{1,2})", m)
    {
        h := m1 + 0
        mi := m2 + 0
    }
    else
    {
        digits := RegExReplace(s, "\D", "")

        if (StrLen(digits) = 3)
        {
            h := SubStr(digits, 1, 1) + 0
            mi := SubStr(digits, 2, 2) + 0
        }
        else if (StrLen(digits) = 4)
        {
            h := SubStr(digits, 1, 2) + 0
            mi := SubStr(digits, 3, 2) + 0
        }
        else
            return ""
    }

    if (h > 23 || mi > 59)
        return ""

    return Format("{:02}:{:02}", h, mi)
}

SSOK_AdminCalendar_UpdateMenuText()
{
    ; 업무용 도구 버튼은 상태표시가 아니라 항상 '행정업무달력' 직접 실행 버튼입니다.
    GuiControl, SSOKWorkTools:, SSOK_WorkTools_AdminCalendar, 행정업무달력
}

SSOK_AdminCalendar_CheckStartupPopup()
{
    global SSOK_AdminCalEnabled
    global SSOK_AdminCalLastShownKey

    SSOK_AdminCalendar_LoadSettings()

    if (!SSOK_AdminCalEnabled)
        return false

    todayKey := A_YYYY . A_MM . A_DD
    ini := SSOK_AdminCalendar_GetIniFile()

    IniRead, morningShownDate, %ini%, AdminCalendar, MorningStartupShownDate,
    if (morningShownDate = todayKey)
        return false

    SSOK_AdminCalLastShownKey := todayKey . "|STARTUP"
    SSOK_AdminCalendar_ShowTodayPopup(false)
    IniWrite, %todayKey%, %ini%, AdminCalendar, MorningStartupShownDate
    return true
}

SSOK_AdminCalendar_CheckNow()
{
    global SSOK_AdminCalEnabled
    global SSOK_AdminCalUse1, SSOK_AdminCalUse2, SSOK_AdminCalUse3, SSOK_AdminCalUse4
    global SSOK_AdminCalTime1, SSOK_AdminCalTime2, SSOK_AdminCalTime3, SSOK_AdminCalTime4
    global SSOK_AdminCalLastShownKey

    SSOK_AdminCalendar_LoadSettings()

    if (!SSOK_AdminCalEnabled)
        return

    now := Format("{:02}:{:02}", A_Hour + 0, A_Min + 0)
    todayKey := A_YYYY . A_MM . A_DD
    ini := SSOK_AdminCalendar_GetIniFile()

    ; 오늘 최초 팝업은 프로그램 시작/절전 복귀 시 별도로 처리하므로 기존 09:00 예약은 중복으로 띄우지 않습니다.
    if (now = "09:00")
        return

    ; 퇴근 시각 16:30에는 내일의 업무 일정을 하루 1회 표시하고 5초 뒤 자동으로 닫습니다.
    if (now = "16:30")
    {
        IniRead, eveningShownDate, %ini%, AdminCalendar, TomorrowPopupShownDate,
        if (eveningShownDate != todayKey)
        {
            IniWrite, %todayKey%, %ini%, AdminCalendar, TomorrowPopupShownDate
            tomorrowTs := todayKey . "000000"
            EnvAdd, tomorrowTs, 1, Days
            tomorrowYmd := SubStr(tomorrowTs, 1, 8)
            SSOK_AdminCalLastShownKey := todayKey . "|16:30-TOMORROW"
            SSOK_AdminCalendar_ShowDatePopup(tomorrowYmd, false, 5000)
        }
        return
    }

    matched := false

    if (SSOK_AdminCalUse1 && now = SSOK_AdminCalTime1)
        matched := true
    else if (SSOK_AdminCalUse2 && now = SSOK_AdminCalTime2)
        matched := true
    else if (SSOK_AdminCalUse3 && now = SSOK_AdminCalTime3)
        matched := true
    else if (SSOK_AdminCalUse4 && now = SSOK_AdminCalTime4)
        matched := true

    if (!matched)
        return

    key := todayKey . "|" . now

    if (SSOK_AdminCalLastShownKey = key)
        return

    SSOK_AdminCalLastShownKey := key
    SSOK_AdminCalendar_ShowTodayPopup(false)
}

SSOK_AdminCalendar_ShowTodayPopup(manual := false)
{
    todayYmd := A_YYYY . A_MM . A_DD
    SSOK_AdminCalendar_ShowDatePopup(todayYmd, manual)
}

SSOK_AdminCalendar_ShowDatePopup(targetYmd := "", manual := false, autoHideMs := 0)
{
    global SSOK_AdminCalSelectedDate, SSOK_OrgName

    if !RegExMatch(targetYmd, "^\d{8}$")
        targetYmd := A_YYYY . A_MM . A_DD

    SSOK_AdminCalSelectedDate := targetYmd
    result := SSOK_AdminCalendar_GetScheduleForDate(targetYmd)

    y := SubStr(targetYmd, 1, 4) + 0
    m := SubStr(targetYmd, 5, 2) + 0
    d := SubStr(targetYmd, 7, 2) + 0
    todayYmd := A_YYYY . A_MM . A_DD
    tomorrowTs := todayYmd . "000000"
    EnvAdd, tomorrowTs, 1, Days
    tomorrowYmd := SubStr(tomorrowTs, 1, 8)

    if (targetYmd = todayYmd)
        title := "오늘의 교육행정 업무 일정"
    else if (targetYmd = tomorrowYmd)
        title := "내일의 교육행정 업무 일정"
    else
        title := m . "월 " . d . "일 교육행정 업무 일정"

    ; 선택한 날짜가 속한 주의 학사일정 + 선택한 날짜의 급식을 함께 조회합니다.
    schoolWeek := SSOK_AdminCalendar_GetMySchoolWeekScheduleForDate(targetYmd)
    schoolLine := IsObject(schoolWeek) ? schoolWeek.text : ""
    schoolMeal := SSOK_AdminCalendar_GetMySchoolMealsForDate(targetYmd)
    mealLine := IsObject(schoolMeal) ? schoolMeal.text : ""

    if (result.sejong)
        title .= " - 세종" . (SSOK_OrgName != "" ? "(" . SSOK_OrgName . ")" : "")
    seoulEvents := (IsObject(result) && IsObject(result.seoulEvents)) ? result.seoulEvents : []
    jeonbukEvents := (IsObject(result) && IsObject(result.jeonbukEvents)) ? result.jeonbukEvents : []
    SSOK_AdminCalendar_ShowPopupColumns(title, seoulEvents, jeonbukEvents, schoolLine, mealLine, targetYmd, result.seoulError, result.jeonbukError, autoHideMs, result.busanEvents, result.busanError, result.sejong)
}

SSOK_AdminCalendar_ShiftSelectedDate(deltaDays)
{
    global SSOK_AdminCalSelectedDate

    ymd := SSOK_AdminCalSelectedDate
    if !RegExMatch(ymd, "^\d{8}$")
        ymd := A_YYYY . A_MM . A_DD

    ts := ymd . "000000"
    EnvAdd, ts, %deltaDays%, Days
    SSOK_AdminCalendar_ShowDatePopup(SubStr(ts, 1, 8), true)
}

SSOK_AdminCalendar_ShowPopup(title, body, duration := 8500)
{
    global SSOK_AdminCalPopupHwnd

    Gui, SSOKAdminCalPopup:Destroy
    Gui, SSOKAdminCalPopup:New, +AlwaysOnTop -Caption +ToolWindow +Border +HwndSSOK_AdminCalPopupHwnd
    Gui, SSOKAdminCalPopup:Color, FFF8D8
    Gui, SSOKAdminCalPopup:Margin, 22, 16

    ; 오류/안내 팝업도 기본 크기 글꼴을 사용합니다.
    Gui, SSOKAdminCalPopup:Font, s9 Bold, Malgun Gothic
    Gui, SSOKAdminCalPopup:Add, Text, w620 h24 Center, %title%
    Gui, SSOKAdminCalPopup:Font, s9 Normal, Malgun Gothic
    Gui, SSOKAdminCalPopup:Add, Text, y+8 w620 Center, %body%
    Gui, SSOKAdminCalPopup:Add, Button, x272 y+16 w120 h30 gSSOK_AdminCalendar_PopupHide, 확인

    SysGet, SSOK_AdminWork, MonitorWorkArea
    workLeft := SSOK_AdminWorkLeft
    workRight := SSOK_AdminWorkRight
    workTop := SSOK_AdminWorkTop
    if (workLeft = "")
        workLeft := 0
    if (workRight = "" || workRight <= workLeft)
        workRight := A_ScreenWidth
    if (workTop = "")
        workTop := 0

    popupOuterW := 664
    popupX := workLeft + ((workRight - workLeft - popupOuterW) // 2)
    popupY := workTop + 28
    if (popupX < workLeft)
        popupX := workLeft
    if (popupY < workTop)
        popupY := workTop

    SetTimer, SSOK_AdminCalendar_PopupHide, Off
    Gui, SSOKAdminCalPopup:Show, x%popupX% y%popupY% AutoSize NoActivate, %title%
}

SSOK_AdminCalendar_ShowSchoolOnlyPopup(title, schoolLine, mealLine := "")
{
    global SSOK_AdminCalPopupHwnd, SSOK_AdminCalSchoolBody

    schoolDisplay := Trim(schoolLine)
    mealDisplay := Trim(mealLine)
    if (schoolDisplay = "" && mealDisplay = "")
        return

    Gui, SSOKAdminCalPopup:Destroy
    Gui, SSOKAdminCalPopup:New, +AlwaysOnTop -Caption +ToolWindow +Border +HwndSSOK_AdminCalPopupHwnd
    Gui, SSOKAdminCalPopup:Color, FFF8D8
    Gui, SSOKAdminCalPopup:Margin, 18, 12

    ; 가로폭은 유지하고, 본문 글꼴은 주간일정 기준 8pt로 통일
    Gui, SSOKAdminCalPopup:Font, s8 Bold, Malgun Gothic
    Gui, SSOKAdminCalPopup:Add, Text, x20 y13 w920 h22 Center, %title%

    nextY := 45
    if (schoolDisplay != "")
    {
        Gui, SSOKAdminCalPopup:Font, s8 Bold c30445A, Malgun Gothic
        Gui, SSOKAdminCalPopup:Add, Text, x24 y%nextY% w910 vSSOK_AdminCalSchoolBody Left, %schoolDisplay%
        GuiControlGet, schoolPos, Pos, SSOK_AdminCalSchoolBody
        schoolH := schoolPosH
        if (schoolH < 18)
            schoolH := 18
        nextY += schoolH + 4
    }

    ; 조식/중식/석식은 라벨과 내용을 분리해 줄바꿈되어도 내용 시작점에 맞춰 들여쓰기
    if (mealDisplay != "")
        nextY := SSOK_AdminCalendar_AddMealRows(mealDisplay, 24, nextY, 910)

    buttonY := nextY + 4
    Gui, SSOKAdminCalPopup:Add, Button, x420 y%buttonY% w120 h28 gSSOK_AdminCalendar_PopupHide, 확인
    linkY := buttonY + 4
    Gui, SSOKAdminCalPopup:Font, s8 underline c0066CC, Malgun Gothic
    Gui, SSOKAdminCalPopup:Add, Text, x550 y%linkY% w135 h20 +0x200 Center gSSOK_AdminCalendar_OpenMealInfo, 식단정보 바로가기
    Gui, SSOKAdminCalPopup:Add, Text, x690 y%linkY% w135 h20 +0x200 Center gSSOK_AdminCalendar_OpenScheduleInfo, 학사정보 바로가기
    Gui, SSOKAdminCalPopup:Font, s7 underline c666666, Malgun Gothic
    Gui, SSOKAdminCalPopup:Add, Text, x875 y%linkY% w60 h20 +0x200 Center gSSOK_AdminCalendar_OpenSettings, 설정

    SysGet, SSOK_AdminWork, MonitorWorkArea
    workLeft := SSOK_AdminWorkLeft
    workRight := SSOK_AdminWorkRight
    workTop := SSOK_AdminWorkTop
    if (workLeft = "")
        workLeft := 0
    if (workRight = "" || workRight <= workLeft)
        workRight := A_ScreenWidth
    if (workTop = "")
        workTop := 0

    popupOuterW := 960
    popupX := workLeft + ((workRight - workLeft - popupOuterW) // 2)
    popupY := workTop + 24
    if (popupX < workLeft)
        popupX := workLeft
    if (popupY < workTop)
        popupY := workTop

    SetTimer, SSOK_AdminCalendar_PopupHide, Off
    Gui, SSOKAdminCalPopup:Show, x%popupX% y%popupY% AutoSize NoActivate, %title%
}

SSOK_AdminCalendar_PrintMonth(ymd, mealsOnly)
{
    global SSOK_AdminCalPopupHwnd
    ym := SubStr(ymd,1,6), first := ym . "01", last := ym . "28"
    EnvAdd, last, 4, Days
    last := SubStr(last,1,6) . "01"
    EnvAdd, last, -1, Days
    last := SubStr(last,1,8)
    ToolTip, % mealsOnly ? "월간 급식을 불러오는 중입니다." : "월간 일정을 불러오는 중입니다."
    try
    {
        ini := SSOK_AdminCalendar_GetIniFile()
        IniRead, office, %ini%, MySchool, OfficeCode, %A_Space%
        IniRead, school, %ini%, MySchool, SchoolCode, %A_Space%
        IniRead, name, %ini%, MySchool, Name, %A_Space%
        IniRead, org, %ini%, MajorTodos, OrgName, %A_Space%
        days := {}, note := "", focus := ""
        Loop, % SubStr(last,7,2)+0
        {
            dt := ym . Format("{:02}",A_Index)
            if (mealsOnly)
            {
                days["d" . dt] := {meal:""}
                continue
            }
            result := SSOK_AdminCalendar_GetScheduleForDate(dt)
            err := result.seoulError . result.jeonbukError . result.busanError
            if (err != "")
                throw Exception("월간 업무 조회 실패: " . err)
            if IsObject(result.sejong)
                focus := result.sejong.focus
            days["d" . dt] := {work:SSOK_AdminCalendar_FormatEventsAll(result.events), school:"", meal:""}
        }
        if (Trim(office) != "" && Trim(school) != "" && name = org)
        {
            api := mealsOnly ? "mealServiceDietInfo" : "SchoolSchedule"

            params := {"ATPT_OFCDC_SC_CODE":office, "SD_SCHUL_CODE":school}
            prefix := api = "SchoolSchedule" ? "AA_" : "MLSV_"
            params[prefix . "FROM_YMD"] := first
            params[prefix . "TO_YMD"] := last
            resp := SSOK_AdminCalendar_NeisHttpGet(SSOK_AdminCalendar_NeisBuildUrl(api, params, 1000))
            if (!resp.ok || !InStr(resp.text,"<row>"))
                note .= (api = "SchoolSchedule" ? " / 학사" : " / 급식") . (InStr(resp.text,"INFO-200") ? " 자료 없음" : " 조회 실패")
            if (api = "SchoolSchedule")
            {
                for _, ev in SSOK_AdminCalendar_ParseNeisSchoolSchedule(resp.text)
                    if days.HasKey("d" . ev.date)
                        days["d" . ev.date].school .= ev.name . "`n"
            }
            else
            {
                for _, meal in SSOK_AdminCalendar_ParseNeisMeals(resp.text)
                    if days.HasKey("d" . meal.date)
                        days["d" . meal.date].meal .= meal.mealType . "  " . meal.dish . "`n"
            }

        }
        else if (mealsOnly)
            throw Exception("급식 출력 전에 우리학교를 설정해 주세요.")
        else
            name := "", note := "학교 미설정 / 학사일정 제외"
        if (focus != "")
            note := "세종 " . (SubStr(ym,1,4) = 2027 ? "" : "(2027년 기준 예상) ") . note
        html := SSOK_AdminCalendar_PrintHtml(first, days, focus, name . " " . note, mealsOnly)
        path := A_Temp . "\SSOK-calendar-" . (mealsOnly ? "meal-" : "schedule-") . ym . "-" . A_TickCount . ".html"
        file := FileOpen(path, "w", "UTF-8")
        if !IsObject(file)
            throw Exception("인쇄 미리보기 파일을 만들 수 없습니다.")
        file.Write(html)
        file.Close()
        Run, % path
        Gui, SSOKAdminCalPopup:Destroy
    }
    catch e
    {
        ToolTip
        MsgBox, 48, 월간 달력 출력, % e.Message
    }
    finally
    {
        ToolTip
    }
}

SSOK_AdminCalendar_PrintEscape(value)
{
    return StrReplace(StrReplace(StrReplace(Trim(value,"`r`n "), "&","&amp;"), "<","&lt;"), ">","&gt;")
}

SSOK_AdminCalendar_PrintHtml(first, days, focus, note, mealsOnly)
{
    FormatTime, weekday, %first%, WDay
    title := SubStr(first,1,4) . "년 " . (SubStr(first,5,2)+0) . "월 " . (mealsOnly ? "급식표" : "행정업무 및 학사일정")
    fields := mealsOnly ? ["meal"] : ["school","work"]
    html := "
(
<!doctype html><html lang='ko'><meta charset='utf-8'><title>월간 달력</title>
<style>
@page{size:A4 landscape;margin:6mm}
*{box-sizing:border-box}body{margin:0;font-family:'Malgun Gothic',sans-serif;color:#182f44}
main{width:284mm;height:197mm;margin:auto}article{transform-origin:top left}
header{display:flex;justify-content:space-between;align-items:center;margin-bottom:1mm;font-size:9pt}
b{font-size:14pt}table{border-collapse:collapse;table-layout:fixed;width:284mm}
th,td{border:1px solid #92a5b4;padding:.65mm;vertical-align:top}
th{background:#edf4fa}td{height:19mm;line-height:1.22;overflow-wrap:anywhere}
td:first-child strong,th:first-child{color:#ab3030}td:last-child strong,th:last-child{color:#205daa}
div,footer{white-space:pre-line}strong{font-size:1.12em}
.school{color:#164888;font-weight:bold}.meal{color:#176448;border-top:1px dotted #90ada5;margin-top:.4mm}
footer{columns:2;column-gap:5mm;margin-top:1mm;line-height:1.25}
nav{text-align:center;padding:12px}button{padding:6px 18px}
@media print{nav{display:none}main{overflow:hidden}}
</style><nav><button onclick='window.print()'>인쇄 / PDF 저장</button></nav><main><article><header><b>
)"
    html := StrReplace(html, "<title>월간 달력</title>", "<title>" . title . "</title>")
    html .= title . "</b>" . SSOK_AdminCalendar_PrintEscape(note) . "</header><table><thead><tr>"
    for _, wd in ["일","월","화","수","목","금","토"]
        html .= "<th>" . wd . "</th>"
    html .= "</tr></thead><tbody>"
    Loop, % 7 * Ceil((weekday-1 + days.Count()) / 7)
    {
        n := A_Index - weekday + 1
        if (Mod(A_Index,7) = 1)
            html .= "<tr>"
        html .= "<td>"
        if (n > 0 && n <= days.Count())
        {
            item := days["d" . SubStr(first,1,6) . Format("{:02}",n)]
            html .= "<strong>" . n . "</strong>"
            for _, key in fields
                if (item[key] != "")
                    html .= "<div class='" . key . "'>" . SSOK_AdminCalendar_PrintEscape(item[key]) . "</div>"
        }
        html .= "</td>"
        if (!Mod(A_Index,7))
            html .= "</tr>"
    }
    html .= "</tbody></table>"
    if (!mealsOnly && focus != "")
        html .= "<footer><strong>이달의 중점사항</strong>`n" . SSOK_AdminCalendar_PrintEscape(focus) . "</footer>"
    return html . "
(
</article></main><script>
const sheet=document.querySelector('main'),page=document.querySelector('article');
function fit(){
 page.style.transform='none';
 for(let size=10;size>=5;size-=0.25){
  page.style.fontSize=size+'pt';
  if(page.scrollHeight<=sheet.clientHeight-2)break;
 }
 const scale=Math.min(1,(sheet.clientHeight-2)/page.scrollHeight,(sheet.clientWidth-1)/page.scrollWidth);
 page.style.transform='scale('+scale+')';
 }
window.onbeforeprint=fit;
document.fonts.ready.then(()=>{fit()});
</script></html>
)"
}

SSOK_AdminCalendar_EditHeight(hwnd)
{
    ; EM_GETLINECOUNT includes wrapped lines at the actual control width.
    lines := DllCall("SendMessage", "Ptr", hwnd, "UInt", 0xBA, "Ptr", 0, "Ptr", 0)
    font := DllCall("SendMessage", "Ptr", hwnd, "UInt", 0x31, "Ptr", 0, "Ptr", 0, "Ptr")
    dc := DllCall("GetDC", "Ptr", hwnd, "Ptr")
    old := DllCall("SelectObject", "Ptr", dc, "Ptr", font, "Ptr")
    VarSetCapacity(metrics, 64, 0)
    DllCall("GetTextMetrics", "Ptr", dc, "Ptr", &metrics)
    DllCall("SelectObject", "Ptr", dc, "Ptr", old)
    DllCall("ReleaseDC", "Ptr", hwnd, "Ptr", dc)
    return Ceil(lines * NumGet(metrics, 0, "Int") * 96 / A_ScreenDPI) + 10
}

SSOK_AdminCalendar_ShowPopupColumns(title, seoulEvents, jeonbukEvents, schoolLine := "", mealLine := "", targetYmd := "", seoulError := "", jeonbukError := "", autoHideMs := 0, busanEvents := "", busanError := "", sejong := "", category := "오늘 일정")
{
    global SSOK_AdminCalPopupHwnd, SSOK_AdminCalSeoulBody, SSOK_AdminCalBusanBody, SSOK_AdminCalJeonbukBody
    global SSOK_AdminCalSchoolBody, SSOK_AdminCalSelectedDate, SSOK_AdminCalDatePick, SSOK_AdminCalDaily, SSOK_AdminCalUseSeoul, SSOK_AdminCalUseBusan, SSOK_AdminCalUseJeonbuk, SSOK_AdminCalView

    if !RegExMatch(targetYmd, "^\d{8}$")
        targetYmd := (RegExMatch(SSOK_AdminCalSelectedDate, "^\d{8}$") ? SSOK_AdminCalSelectedDate : A_YYYY . A_MM . A_DD)
    SSOK_AdminCalSelectedDate := targetYmd

    seoulText := SSOK_AdminCalendar_FormatEventsAll(seoulEvents)


    busanText := SSOK_AdminCalendar_FormatEventsAll(busanEvents)
    if (busanError != "")
        busanText := "조회 실패: " . busanError
    jeonbukText := SSOK_AdminCalendar_FormatEventsAll(jeonbukEvents)
    if (seoulError != "")
        seoulText := "조회 실패: " . seoulError
    if (jeonbukError != "")
        jeonbukText := "조회 실패: " . jeonbukError
    schoolDisplay := Trim(schoolLine)
    mealDisplay := Trim(mealLine)

    if (SSOK_AdminCalUseSeoul && seoulText = "")
        seoulText := "-"
    if (SSOK_AdminCalUseBusan && busanText = "")
        busanText := "-"
    if (SSOK_AdminCalUseJeonbuk && jeonbukText = "")
        jeonbukText := "-"
    seoulDisplay := (seoulText = "" ? " " : seoulText)
    busanDisplay := (busanText = "" ? " " : busanText)
    jeonbukDisplay := (jeonbukText = "" ? " " : jeonbukText)

    Gui, SSOKAdminCalPopup:Destroy
    Gui, SSOKAdminCalPopup:New, +AlwaysOnTop -Caption +ToolWindow +Border +HwndSSOK_AdminCalPopupHwnd
    Gui, SSOKAdminCalPopup:Color, FFF8D8
    Gui, SSOKAdminCalPopup:Margin, 18, 12

    ; 제목: 선택한 날짜를 표시합니다. 처음 열 때는 오늘 날짜입니다.
    Gui, SSOKAdminCalPopup:Font, s8 Bold, Malgun Gothic
    Gui, SSOKAdminCalPopup:Add, Text, x20 y10 w920 h22 Center, %title%

    ; 날짜 선택: 이전날 / 직접 선택 / 다음날 / 오늘
    chooseDate := targetYmd . "000000"
    Gui, SSOKAdminCalPopup:Font, s8 Normal c222222, Malgun Gothic
    Gui, SSOKAdminCalPopup:Add, Button, x24 y36 w32 h25 gSSOK_AdminCalendar_DatePrev, <
    Gui, SSOKAdminCalPopup:Font, s10 Normal c222222, Malgun Gothic
    Gui, SSOKAdminCalPopup:Add, DateTime, x62 y34 w185 h29 vSSOK_AdminCalDatePick gSSOK_AdminCalendar_DatePickChanged Choose%chooseDate%, yyyy-MM-dd dddd
    Gui, SSOKAdminCalPopup:Font, s8 Normal c222222, Malgun Gothic
    Gui, SSOKAdminCalPopup:Add, Button, x253 y36 w32 h25 gSSOK_AdminCalendar_DateNext, >
    Gui, SSOKAdminCalPopup:Add, Button, x291 y36 w54 h25 gSSOK_AdminCalendar_DateToday, 오늘 
    Gui, SSOKAdminCalPopup:Add, Text, x626 y36 w38 h25 +0x200 Center, 출력:
    Gui, SSOKAdminCalPopup:Add, Button, x666 y36 w68 h25 gSSOK_AdminCalendar_Print, 업무일정
    Gui, SSOKAdminCalPopup:Add, Button, x737 y36 w60 h25 gSSOK_AdminCalendar_Print, 식단표
    Gui, SSOKAdminCalPopup:Add, Button, x800 y36 w60 h25 gSSOK_AdminCalendar_ShowTimetable, 시간표
    Gui, SSOKAdminCalPopup:Add, Button, x863 y36 w72 h25 gSSOK_AdminCalendar_ShowYearSchedule, 학사일정
    SSOK_AdminCalView := ""

    if IsObject(sejong)
    {
        SSOK_AdminCalView := {title:title, school:schoolLine, meal:mealLine, date:targetYmd, panel:sejong}
        selected := RTrim(sejong.groups[category], "`r`n")
        Gui, SSOKAdminCalPopup:Font, s8 Bold c30445A, Malgun Gothic
        bx := 24, by := 71
        for _, option in StrSplit(sejong.options, "|")
        {
            bw := Max(54, StrLen(option)*12 + 18)
            if (bx + bw > 940)
                bx := 24, by += 27
            if (option = category)
                Gui, SSOKAdminCalPopup:Font, s8 Bold Underline c255C7B, Malgun Gothic
            else
                Gui, SSOKAdminCalPopup:Font, s8 Norm c525D63, Malgun Gothic
            Gui, SSOKAdminCalPopup:Add, Text, x%bx% y%by% w%bw% h22 Center +0x200 gSSOK_AdminCalendar_Filter, %option%
            bx += bw + 5
        }
        Gui, SSOKAdminCalPopup:Font, s8 Norm Bold c30445A, Malgun Gothic
        headingY := by + 26, bodyTop := headingY + 20
        Gui, SSOKAdminCalPopup:Add, Text, x24 y%headingY% w310 h18, % category = "오늘 일정" ? "주간 일정" : (SubStr(targetYmd,5,2)+0) . "월 업무 일정 / " . category
        if (category = "오늘 일정")
            Gui, SSOKAdminCalPopup:Add, Text, x342 y%headingY% w130 h18 Right c155E8D gSSOK_AdminCalendar_Manage, + 추가 / 삭제
        Gui, SSOKAdminCalPopup:Add, Text, x490 y%headingY% w450 h18, % (SubStr(targetYmd,5,2)+0) . "월 중점사항"
        Gui, SSOKAdminCalPopup:Font, s8 Normal c30445A, Malgun Gothic
        Gui, SSOKAdminCalPopup:Add, Edit, x24 y%bodyTop% w448 h210 ReadOnly Multi -VScroll hwndleftBox vSSOK_AdminCalDaily, %selected%
        Gui, SSOKAdminCalPopup:Add, Edit, x490 y%bodyTop% w450 h210 ReadOnly Multi -VScroll hwndrightBox, % sejong.focus
        leftH := SSOK_AdminCalendar_EditHeight(leftBox)
        rightH := SSOK_AdminCalendar_EditHeight(rightBox)
        boxH := Min(210, Max(38, leftH, rightH))
        GuiControl, SSOKAdminCalPopup:Move, %leftBox%, h%boxH%
        GuiControl, SSOKAdminCalPopup:Move, %rightBox%, h%boxH%
        if (leftH > boxH)
            GuiControl, SSOKAdminCalPopup:+VScroll, %leftBox%
        if (rightH > boxH)
            GuiControl, SSOKAdminCalPopup:+VScroll, %rightBox%
        nextY := bodyTop + boxH + 10


    }
    else
    {
        ; 해당 지역에 표시할 일정(또는 조회 오류)이 있을 때만 지역명을 표시합니다.
        Gui, SSOKAdminCalPopup:Font, s7 Bold c555555, Malgun Gothic
        if (Trim(seoulText) != "")
            Gui, SSOKAdminCalPopup:Add, Text, x24 y70 w286 h18 Left, 서울
        if (Trim(busanText) != "")
            Gui, SSOKAdminCalPopup:Add, Text, x338 y70 w286 h18 Left, 부산
        if (Trim(jeonbukText) != "")
            Gui, SSOKAdminCalPopup:Add, Text, x654 y70 w286 h18 Left, 전북

        bodyY := 91
        Gui, SSOKAdminCalPopup:Font, s8 Normal c000000, Malgun Gothic
        Gui, SSOKAdminCalPopup:Add, Text, x24 y%bodyY% w286 +0x80 Left vSSOK_AdminCalSeoulBody, %seoulDisplay%
        Gui, SSOKAdminCalPopup:Add, Text, x338 y%bodyY% w286 +0x80 Left vSSOK_AdminCalBusanBody, %busanDisplay%
        Gui, SSOKAdminCalPopup:Add, Text, x654 y%bodyY% w286 +0x80 Left vSSOK_AdminCalJeonbukBody, %jeonbukDisplay%

        GuiControlGet, seoulPos, Pos, SSOK_AdminCalSeoulBody
        GuiControlGet, jeonbukPos, Pos, SSOK_AdminCalJeonbukBody
        GuiControlGet, busanPos, Pos, SSOK_AdminCalBusanBody
        contentH := Max(seoulPosH, busanPosH, jeonbukPosH)
        if (contentH < 18)
            contentH := 18

        ; 세로 구분선은 서울/부산/전북 일정 영역까지만 표시합니다.
        sepY := 68
        sepH := bodyY + contentH - sepY + 2
        Gui, SSOKAdminCalPopup:Add, Progress, x322 y%sepY% w1 h%sepH% cE8E3D3 BackgroundE8E3D3, 100
        Gui, SSOKAdminCalPopup:Add, Progress, x638 y%sepY% w1 h%sepH% cE8E3D3 BackgroundE8E3D3, 100

        nextY := bodyY + contentH + 7
    }
    ; 서울/부산/전북 행정일정과 우리학교 주간일정/급식을 가로선으로 구분
    Gui, SSOKAdminCalPopup:Add, Progress, x24 y%nextY% w916 h1 cD7D1C1 BackgroundD7D1C1, 100
    nextY += 8

    ; 선택한 날짜가 속한 주의 학교 학사일정
    if (schoolDisplay != "")
    {
        Gui, SSOKAdminCalPopup:Font, s8 Bold c30445A, Malgun Gothic
        Gui, SSOKAdminCalPopup:Add, Text, x24 y%nextY% w916 vSSOK_AdminCalSchoolBody Left, %schoolDisplay%
        GuiControlGet, schoolPos, Pos, SSOK_AdminCalSchoolBody
        schoolH := schoolPosH
        if (schoolH < 18)
            schoolH := 18
        nextY += schoolH + 3
    }

    ; 선택한 날짜의 조식/중식/석식
    if (mealDisplay != "")
        nextY := SSOK_AdminCalendar_AddMealRows(mealDisplay, 24, nextY, 916)

    buttonY := nextY + 3
    Gui, SSOKAdminCalPopup:Font, s8 Normal c000000, Malgun Gothic
    Gui, SSOKAdminCalPopup:Add, Button, x420 y%buttonY% w120 h28 gSSOK_AdminCalendar_PopupHide, 확인
    linkY := buttonY + 4
    Gui, SSOKAdminCalPopup:Font, s8 underline c0066CC, Malgun Gothic
    Gui, SSOKAdminCalPopup:Add, Text, x550 y%linkY% w135 h20 +0x200 Center gSSOK_AdminCalendar_OpenMealInfo, 식단정보 바로가기
    Gui, SSOKAdminCalPopup:Add, Text, x690 y%linkY% w135 h20 +0x200 Center gSSOK_AdminCalendar_OpenScheduleInfo, 학사정보 바로가기
    Gui, SSOKAdminCalPopup:Font, s7 underline c666666, Malgun Gothic
    Gui, SSOKAdminCalPopup:Add, Text, x875 y%linkY% w60 h20 +0x200 Center gSSOK_AdminCalendar_OpenSettings, 설정

    SysGet, SSOK_AdminWork, MonitorWorkArea
    workLeft := SSOK_AdminWorkLeft
    workRight := SSOK_AdminWorkRight
    workTop := SSOK_AdminWorkTop
    if (workLeft = "")
        workLeft := 0
    if (workRight = "" || workRight <= workLeft)
        workRight := A_ScreenWidth
    if (workTop = "")
        workTop := 0

    popupOuterW := 960
    popupX := workLeft + ((workRight - workLeft - popupOuterW) // 2)
    popupY := workTop + 24
    if (popupX < workLeft)
        popupX := workLeft
    if (popupY < workTop)
        popupY := workTop

    SetTimer, SSOK_AdminCalendar_PopupHide, Off
    Gui, SSOKAdminCalPopup:Show, x%popupX% y%popupY% AutoSize NoActivate, %title%
    if (autoHideMs > 0)
    {
        hideDelay := -Abs(autoHideMs)
        SetTimer, SSOK_AdminCalendar_PopupHide, %hideDelay%
    }
}

; 급식 행을 "조식:/중식:/석식:" 라벨과 내용으로 나눠 그립니다.
; 내용이 두 줄 이상으로 내려가도 첫 줄의 메뉴 시작 위치에 맞춰 자동 들여쓰기됩니다.
SSOK_AdminCalendar_AddMealRows(mealDisplay, x, y, totalW)
{
    lines := StrSplit(StrReplace(mealDisplay, "`r", ""), "`n")
    labelW := 38
    gap := 5
    bodyX := x + labelW + gap
    bodyW := totalW - labelW - gap

    Gui, SSOKAdminCalPopup:Font, s8 Normal c30445A, Malgun Gothic

    for _, rawLine in lines
    {
        line := Trim(rawLine)
        if (line = "")
            continue

        colonPos := InStr(line, ":")
        if (colonPos > 0)
        {
            label := Trim(SubStr(line, 1, colonPos))
            body := Trim(SubStr(line, colonPos + 1))
        }
        else
        {
            label := ""
            body := line
        }

        if (label != "")
        {
            Gui, SSOKAdminCalPopup:Font, s8 Bold c30445A, Malgun Gothic
            Gui, SSOKAdminCalPopup:Add, Text, x%x% y%y% w%labelW% h18 Left, %label%
        }

        Gui, SSOKAdminCalPopup:Font, s8 Normal c30445A, Malgun Gothic
        Gui, SSOKAdminCalPopup:Add, Text, x%bodyX% y%y% w%bodyW% hwndhMealBody Left, %body%
        GuiControlGet, mealPos, Pos, %hMealBody%
        rowH := mealPosH
        if (rowH < 18)
            rowH := 18
        y += rowH + 2
    }

    return y + 2
}
SSOK_AdminCalendar_GetTodaySchedule()
{
    todayYmd := A_YYYY . A_MM . A_DD
    return SSOK_AdminCalendar_GetScheduleForDate(todayYmd)
}

SSOK_AdminCalendar_Sejong(ymd)
{
    year := SubStr(ymd,1,4), month := SubStr(ymd,5,2)+0, day := SubStr(ymd,7,2)+0
    groups := {"이번달 일정":""}, byDay := {}, focus := "", transfers := "", options := "오늘 일정|이번달 일정", events := []
    previous := ""
    for rowId, row in StrSplit(SSOK_AdminCalendar_SejongRows(month), "`n", "`r")
    {
        f := StrSplit(row, "|"), due := f[1]+0, tag := f[2], task := f[3]
        ; 연속된 비고도 직전 업무에 연결해 날짜 이동과 구분 필터를 함께 적용한다.
        if (tag = "참고/비고" && IsObject(previous))
        {
            previous.task .= "`n" . task
            continue
        }
        if (InStr(task, "안전점검의 날"))
            due := 4
        else if (due && year != 2027)
            due := SSOK_AdminCalendar_RepeatDay(SubStr(ymd,1,6), due, task)


        if (year != 2027)
        {
            task := StrReplace(task, "2026", "{prev}")
            task := StrReplace(task, "2028", "{next}")
            task := StrReplace(task, "2027", year)
            task := StrReplace(task, "{prev}", year-1)
            task := StrReplace(task, "{next}", year+1)
        }
        if (!due)
        {
            if (tag = "이달의중점사항")
            {
                focus .= "· " . task . "`n"
                continue
            }
            transfers .= "· [" . tag . "] " . task . "`n"
        }
        if !byDay.HasKey(due)
            byDay[due] := []
        previous := {id:rowId, tag:tag, task:task}
        byDay[due].Push(previous)
    }

    if (transfers != "")
        focus .= (focus = "" ? "" : "`n") . "[인사이동 시 업무]`n" . transfers

    SSOK_AdminCalendar_LoadMonth(SubStr(ymd,1,6), byDay)
    ; 주말 이동 후 날짜순으로 표시하고 날짜가 없는 인사이동 업무는 마지막에 둔다.
    Loop, 32
    {
        due := Mod(A_Index, 32)
        label := due ? month . "월 " . due . "일" : "인사이동 시"
        for _, item in byDay[due]
        {
            if item.hidden
                continue
            tag := item.tag
            if !groups.HasKey(tag)
            {
                options .= "|" . tag
                groups[tag] := ""
            }
            entry := "[" . tag . "] " . item.task
            groups[tag] .= label . "  · " . item.task . "`n"
            groups["이번달 일정"] .= label . "  " . entry . "`n"
            if (due = day)
                events.Push(entry)
        }
    }
    wDays := ["일", "월", "화", "수", "목", "금", "토"]
    week5 := ""
    curStamp := ymd . "000000"
    shown := 0
    Loop, 10
    {
        if (shown >= 5)
            break
        FormatTime, wIdx, %curStamp%, WDay
        if (wIdx != 1 && wIdx != 7)
        {
            dNum := SubStr(curStamp, 7, 2) + 0
            dayItems := ""
            if (byDay.HasKey(dNum) && SubStr(curStamp, 1, 6) = SubStr(ymd, 1, 6))
            {
                for _, dIt in byDay[dNum]
                    dayItems .= "`n[" . dIt.tag . "] " . StrReplace(dIt.task, "※ ", "`n※ ")
            }
            if (dayItems != "")
            {
                dayItems := Trim(dayItems, "`r`n")
                Sort, dayItems
                dayItems := Trim(RegExReplace(dayItems, "[\r\n]+", "`n"), "`n")
                week5 .= dNum . "일 (" . wDays[wIdx] . ")`n" . dayItems . "`n"
            }
            shown++
        }
        curStamp += 1, Days
    }
    daily := week5 != "" ? Trim(week5, "`n") : "-"
    groups["오늘 일정"] := daily
    panel := {items:byDay.HasKey(day) ? byDay[day] : [], daily:daily, focus:Trim(focus, "`n"), groups:groups, options:options}
    return {ok:true, sejong:panel, events:events, count:events.Length(), text:panel.daily}
}

; 2027년 반복 업무의 기준일과 주말 이동 방향. 그 외 연간 업무는 원본 월일 유지.
SSOK_AdminCalendar_RepeatDay(ym, due, task)
{
    dir := -1
    if RegExMatch(task, "^(직책급 업무수행경비|유지보수용역비|전월 지출증빙서)")
        due := 1, dir := 1
    else if RegExMatch(task, "^(취득물품/재산정리|근로소득·사업소득|방과후강사)")
    {
        stamp := ym . "28"
        EnvAdd, stamp, 4, Days
        stamp := SubStr(stamp,1,6) . "01"
        EnvAdd, stamp, -1, Days
        due := SubStr(stamp,7,2)+0
    }
    else if RegExMatch(task, "^(교직원 및 기간제 급여작업|전월 초과근무내역)")
        due := 4
    else if InStr(task,"교육공무직원 급여작업") = 1
        due := 7
    else if RegExMatch(task,"^(업무추진비 집행내역|학교회계 점검의 날|법인카드 사용내역)")
        due := 10
    else if RegExMatch(task,"^(원천징수이행상황신고|4대보험료 납부)")
        due := 10, dir := 1
    else if InStr(task,"신용카드 대금") = 1
        due := due < 20 ? 12 : 27, dir := 1
    else if InStr(task,"일용근로자 근로내용확인신고") = 1
        due := 15
    else if (task = "급여")
        due := 17
    else if InStr(task,"계약제교원 4대보험 기관부담금") = 1
        due := 27
    else
        return due
    Loop, 5
    {
        stamp := ym . Format("{:02}",due)
        FormatTime, wd, %stamp%, WDay
        fixedHoliday := RegExMatch(SubStr(stamp,5,4), "^(0101|0301|0501|0505|0606|0815|1003|1009|1225)$")
        if (wd != 1 && wd != 7 && !fixedHoliday)
            break
        due += dir
    }
    return due
}

; 2027년 학교행정 업무달력 전체 일정 시트 (일|구분|업무 및 비고)
SSOK_AdminCalendar_SejongRows(month)
{
    if (month = 1)
        return "
(
0|이달의중점사항|[인사(급여관련)] 초과근무통보, 4대보험취득, 부양가족 및 원천공제, 맞춤형복지 기관변경
0|이달의중점사항|[인사(시설관련)] 소방안전관리자 선해임(해당시), 소방계획서 수정, 어린이놀이시설, 승강기안전관리자 변경
0|이달의중점사항|[인사(기타)] 담당자 업무분장(기록물, 안전보건), 업무권한(과제카드, 회계 등) 부여, 비상연락망 정비, 행정정보공동이용 신청(반납)
0|이달의중점사항|2026년 귀속 연말정산
0|이달의중점사항|학교회계 본예산안 학교운영위원회 제출
4|지출|직책급 업무수행경비
4|지출|유지보수용역비
4|지출|전월 지출증빙서 확인 및 편철
4|보안|보안교육(신규직원·전입직원)
4|시설|안전점검의 날
4|급여|교직원 및 기간제 급여작업(나이스)
4|급여|전월 초과근무내역(나이스/내부결재)
7|급여|교육공무직원 급여작업(나이스)
7|참고/비고|※ 교육공무직원 근속연수 산정
8|지출|업무추진비 집행내역
8|지출|학교회계 점검의 날 (출납검사)
8|지출|법인카드 사용내역
11|급여|원천징수이행상황신고 및 납부(홈택스 및 위택스)
11|급여|4대보험료 납부
12|지출|신용카드 대금
14|급여|일용근로자 근로내용확인신고 (급여지급월의 익월 15일까지)
15|급여|급여
15|물품재산|공유재산 증감보고
15|물품재산|2026년 물품(미술품 포함) 현황 보고서 및 정기재물조사보고서, 2027년도 물품수급관리계획서
18|급여|교직원 연말정산
18|참고/비고|※ 연말정산 간소화서비스 오픈(1월15일) (1월 15일)
18|참고/비고|※ 연말정산 국세청간소화서비스 오픈전 급여담당자 나이스 확인(비과세, 기타소득, 기타공제, 기관공제, 기부금 등)
22|예산|학교회계 가결산
22|예산|학교회계 예산안 편성 및 확정
22|지출|재정보증보험 가입
27|지출|신용카드 대금
27|급여|계약제교원 4대보험 기관부담금 신청
29|물품재산|취득물품/재산정리
29|급여|근로소득·사업소득·인적용역 기타소득 간이지급명세서 & 일용근로소득 지급명세서 (지급월 다음달 말일까지 홈택스 신고)
29|급여|방과후강사 (전)월보수액 신고 (노무제공일 다음달 말일까지 토탈서비스 신고)
)"
    if (month = 2)
        return "
(
0|이달의중점사항|각종 용역 계약 체결
0|이달의중점사항|당해연도 회계 집행 완료(원인행위: 2월 말, 지출결의: 3월20일), 징수결의 완료(2월 말) (원인행위 2월 말 / 지출결의 3월20일 / 징수결의 2월 말)
0|이달의중점사항|간주처리 후 예산 확정(2월 말) (기한: 2월 말)
0|이달의중점사항|기록물 실물 이관(~2월 말) (기한: ~2월 말)
0|이달의중점사항|학교운영위원회 연간 운영계획 수립
0|이달의중점사항|학교발전기금 운용계획 수립
0|이달의중점사항|해빙기 교육시설 안전점검 실시 및 결과 제출
1|지출|직책급 업무수행경비
1|지출|유지보수용역비
1|지출|전월 지출증빙서 확인 및 편철
4|시설|안전점검의 날
4|급여|교직원 및 기간제 급여작업(나이스)
4|급여|전월 초과근무내역(나이스/내부결재)
5|급여|교육공무직원 급여작업(나이스)
5|지출|업무추진비 집행내역
5|지출|학교회계 점검의 날 (출납검사)
5|지출|법인카드 사용내역
10|급여|원천징수이행상황신고 및 납부(홈택스 및 위택스)
10|급여|4대보험료 납부
12|지출|신용카드 대금
12|지출|연간 유지보수 및 용역계약 체결
15|급여|일용근로자 근로내용확인신고 (급여지급월의 익월 15일까지)
17|급여|급여
18|시설|해빙기 교육시설 등 안전점검
22|예산|본예산안 심의 및 학교장 통보
22|발전기금|발전기금 운용계획
25|인사|지방공무원 자기개발계획(나이스)
26|지출|신용카드 대금
26|지출|2026학년도 학교회계, 발전기금회계 원인행위
26|세외|2026학년도 세입세출외현금
26|예산|본예산확정 및 본예산서 공개
26|인사|하반기 공무직 등 근무성적평정
26|기록물|기록물(전년도 생산 및 이관문서)
26|물품재산|취득물품/재산정리
26|급여|계약제교원 4대보험 기관부담금 신청
27|급여|근로소득·사업소득·인적용역 기타소득 간이지급명세서 & 일용근로소득 지급명세서 (지급월 다음달 말일까지 홈택스 신고)
27|급여|방과후강사 (전)월보수액 신고 (노무제공일 다음달 말일까지 토탈서비스 신고)
)"
    if (month = 3)
        return "
(
0|이달의중점사항|[인사(급여관련)] 초과근무통보, 4대보험취득, 부양가족 및 원천공제, 맞춤형복지 기관변경 및 점수배정
0|이달의중점사항|[인사(시설관련)] 소방안전관리자 선해임(해당시), 소방계획서 수정, 어린이놀이시설, 승강기안전관리자 변경
0|이달의중점사항|[인사(기타)] 담당자 업무분장(기록물, 안전보건), 업무권한(과제카드, 회계 등) 부여, 비상연락망 정비, 행정정보공동이용 신청(반납)
0|이달의중점사항|기계설비유지관리자 관리주체 변경 신고(학교장 발령시) (학교장 발령시)
0|이달의중점사항|4분기 회계 집행확인(상품권, 발전기금, 클린재정)
0|급여|초과근무내역 등 통보
0|급여|4대보험 취득
0|급여|부양가족 및 원천공제
0|급여|맞춤형복지 기관변경
0|인사|비상연락망 정비
0|물품재산|분임물품출납원 임명
0|시설|소방계획서 수정(보완)
0|인사|K-에듀파인 업무권한(단위과제카드, 회계, 물품 등) 부여
2|지출|직책급 업무수행경비
2|지출|유지보수용역비
2|지출|전월 지출증빙서 확인 및 편철
2|예산|학교회계 결산전 이입
2|예산|세입세출외 및 발전기금 이월
3|보안|보안교육(신규직원·전입직원)
3|산업안전|안전보건교육(관리대상 신규 현업근로자)
3|세입|수입관리(학생진급처리)
3|세입|스쿨뱅킹등록(계좌번호/신용카드)
4|시설|안전점검의 날
4|급여|교직원 및 기간제 급여작업(나이스)
4|급여|전월 초과근무내역(나이스/내부결재)
5|급여|교육공무직원 급여작업(나이스)
5|참고/비고|※ 교육공무직원 연차유급휴가 미사용수당 급여작업
5|참고/비고|※ 교육공무직원 근속연수 산정
5|학운위|학운위 선출관리위원회 구성
9|학운위|학운위 선거공고 및 선거인명부작성
10|지출|업무추진비 집행내역
10|지출|4분기 상품권구매 사용내역
10|발전기금|4분기 발전기금 접수 및 집행내역
10|지출|학교회계 점검의 날 (출납검사)
10|지출|법인카드 사용내역
10|급여|원천징수이행상황신고 및 납부(홈택스 및 위택스)
10|급여|4대보험료 납부
10|급여|4대보험 취득신고(기간제 등)
10|급여|건강보험 보수총액
10|급여|근로, 퇴직, 사업소득 지급명세서 홈택스 제출
12|지출|신용카드 대금
15|급여|고용산재보험 보수총액
15|급여|일용근로자 근로내용확인신고 (급여지급월의 익월 15일까지)
15|지출|4분기 클린재정 (내부기안)
17|지출|급여
19|학운위|학교운영위원(학부모위원, 교원위원) 선출
19|예산|2026학년도 학교회계 출납폐쇄
19|발전기금|2026학년도 발전기금회계 출납폐쇄
22|세입|2026회계 순세계잉여금 세입 처리
26|급여|계약제교원 4대보험 기관부담금 신청
29|지출|신용카드 대금
30|학운위|학교운영위원(지역위원) 선출
31|물품재산|취득물품/재산정리
31|급여|근로소득·사업소득·인적용역 기타소득 간이지급명세서 & 일용근로소득 지급명세서 (지급월 다음달 말일까지 홈택스 신고)
31|급여|방과후강사 (전)월보수액 신고 (노무제공일 다음달 말일까지 토탈서비스 신고)
)"
    if (month = 4)
        return "
(
0|이달의중점사항|건강·고용보험 연말정산 정산보험료 및 보수월액 반영
0|이달의중점사항|직전 회계연도 결산서 운영위원회 제출(~4월 말), 결산심의 확정(~5월 말) (제출 ~4월 말 / 심의 확정 ~5월 말)
0|이달의중점사항|상반기 교육기본통계 작성
0|이달의중점사항|4월 정보공시 입력 및 점검(전체)
1|지출|직책급 업무수행경비
1|지출|유지보수용역비
1|실시|전월 지출증빙서 확인 및 편철
2|급여|교직원 및 기간제 급여작업(나이스)
2|참고/비고|※ 건강·노인요양/고용보험 연말정산보험료 급여반영, 보수월액 변경
2|급여|전월 초과근무내역(나이스/내부결재)
5|시설|안전점검의 날
5|정보공개|상반기 교육기본통계
7|급여|교육공무직원 급여작업(나이스)
9|지출|업무추진비 집행내역
9|지출|학교회계 점검의 날 (출납검사)
9|지출|법인카드 사용내역
12|급여|원천징수이행상황신고 및 납부(홈택스 및 위택스)
12|급여|4대보험료 납부
12|지출|신용카드 대금
15|학운위|운영위원장 및 부위원장 선출
15|급여|일용근로자 근로내용확인신고 (급여지급월의 익월 15일까지)
16|지출|급여
27|지출|신용카드 대금
27|급여|계약제교원 4대보험 기관부담금 신청
30|물품재산|취득물품/재산정리
30|급여|근로소득·사업소득·인적용역 기타소득 간이지급명세서 & 일용근로소득 지급명세서 (지급월 다음달 말일까지 홈택스 신고)
30|급여|방과후강사 (전)월보수액 신고 (노무제공일 다음달 말일까지 토탈서비스 신고)
)"
    if (month = 5)
        return "
(
0|이달의중점사항|학교회계 결산 심의결과 통보(~5월 말) (기한: ~5월 말)
0|이달의중점사항|상반기 소방훈련(교육)
0|이달의중점사항|여름철 교육시설 안전점검 실시 및 결과 제출
0|이달의중점사항|5월 정보공시 입력 및 점검(초등·중등)
4|지출|직책급 업무수행경비
4|지출|유지보수용역비
4|지출|전월 지출증빙서 확인 및 편철
4|시설|안전점검의 날
4|급여|교직원 및 기간제 급여작업(나이스)
4|급여|전월 초과근무내역(나이스/내부결재)
7|급여|교육공무직원 급여작업(나이스)
7|참고/비고|※ 교육공무직원 근속연수 산정
7|지출|업무추진비 집행내역
7|지출|학교회계 점검의 날 (출납검사)
7|지출|법인카드 사용내역
10|급여|원천징수이행상황신고 및 납부(홈택스 및 위택스)
10|급여|4대보험료 납부
12|지출|신용카드 대금
14|급여|일용근로자 근로내용확인신고 (급여지급월의 익월 15일까지)
17|급여|급여
27|지출|신용카드 대금
27|급여|계약제교원 4대보험 기관부담금 신청
28|기록물|전년도 기록물 정리 및 생산현황 보고 (별도 공문안내)
28|발전기금|학교발전기금 결산 보고
28|시설|한국교육시설안전원 교육시설공제 추가 가입
28|물품재산|취득물품/재산정리
31|급여|근로소득·사업소득·인적용역 기타소득 간이지급명세서 & 일용근로소득 지급명세서 (지급월 다음달 말일까지 홈택스 신고)
31|급여|방과후강사 (전)월보수액 신고 (노무제공일 다음달 말일까지 토탈서비스 신고)
)"
    if (month = 6)
        return "
(
0|이달의중점사항|정기자체보안점검(연1회) (연1회)
0|이달의중점사항|지방공무원 근평 실시 및 제출, 휴직자 복무실태 점검
0|이달의중점사항|공유재산 실태조사 추진
0|이달의중점사항|1분기 회계 집행 확인(상품권, 발전기금, 클린재정)
1|지출|직책급 업무수행경비
1|지출|유지보수용역비
1|지출|전월 지출증빙서 확인 및 편철
1|보안|정기자체보안점검(연중1회, 6월) (연중 1회)
4|시설|안전점검의 날
4|급여|교직원 및 기간제 급여작업(나이스)
4|급여|전월 초과근무내역(나이스/내부결재)
7|급여|교육공무직원 급여작업(나이스)
10|지출|업무추진비 집행내역
10|지출|1분기 상품권구매 사용내역
10|발전기금|1분기 발전기금 접수 및 집행내역
10|지출|학교회계 점검의 날 (출납검사)
10|지출|법인카드 사용내역
10|급여|원천징수이행상황신고 및 납부(홈택스 및 위택스)
10|급여|4대보험료 납부
14|지출|신용카드 대금
15|급여|일용근로자 근로내용확인신고 (급여지급월의 익월 15일까지)
15|지출|1분기 클린재정 (내부기안)
17|급여|급여
18|시설|장마철 대비 시설 점검(배수로, 홈통 등 정비)
25|급여|계약제교원 4대보험 기관부담금 신청
28|지출|신용카드 대금
28|세입|상반기 이자수입
29|인사|지방공무원 상반기 근평자료
29|인사|지방공무원 휴직자 복무실태
29|물품재산|취득물품/재산정리
29|급여|근로소득·사업소득·인적용역 기타소득 간이지급명세서 & 일용근로소득 지급명세서 (지급월 다음달 말일까지 홈택스 신고)
29|급여|방과후강사 (전)월보수액 신고 (노무제공일 다음달 말일까지 토탈서비스 신고)
)"
    if (month = 7)
        return "
(
0|이달의중점사항|[인사(급여관련)] 초과근무통보, 4대보험취득, 부양가족 및 원천공제, 맞춤형복지 기관변경
0|이달의중점사항|[인사(시설관련)] 소방안전관리자 선해임(해당시), 소방계획서 수정, 어린이놀이시설, 승강기안전관리자 변경
0|이달의중점사항|[인사(기타)] 담당자 업무분장(기록물, 안전보건), 업무권한(과제카드, 회계 등) 부여, 비상연락망 정비, 행정정보공동이용 신청(반납)
0|이달의중점사항|(방학 중 비근무 교육공무직원) 방학 중 근무일 내부결재 및 NEIS 복무 확인
0|이달의중점사항|국민연금 기준소득월액 및 보험료 변경 반영
1|지출|직책급 업무수행경비
1|지출|유지보수용역비
1|실시|전월 지출증빙서 확인 및 편철
1|실시|보안교육(신규직원·전입직원)
2|실시|교직원 및 기간제 급여작업(나이스)
2|참고/비고|※ 국민연금 보수월액 변경
2|확인|전월 초과근무내역(나이스/내부결재)
5|점검|안전점검의 날
7|실시|교육공무직원 급여작업(나이스)
7|참고/비고|※ 교육공무직원 근속연수 산정
9|공개|업무추진비 집행내역
9|점검|학교회계 점검의 날 (출납검사)
9|점검|법인카드 사용내역
12|납부|원천징수이행상황신고 및 납부(홈택스 및 위택스)
12|납부|4대보험료 납부
12|지출|신용카드 대금
15|신고|일용근로자 근로내용확인신고 (급여지급월의 익월 15일까지)
15|점검|여름철 교육시설 등 안전점검
16|지출|급여
27|지출|신용카드 대금
27|신청|계약제교원 4대보험 기관부담금 신청
30|등록|취득물품/재산정리
30|신고|근로소득·사업소득·인적용역 기타소득 간이지급명세서 & 일용근로소득 지급명세서 (지급월 다음달 말일까지 홈택스 신고)
30|신고|방과후강사 (전)월보수액 신고 (노무제공일 다음달 말일까지 토탈서비스 신고)
)"
    if (month = 8)
        return "
(
0|이달의중점사항|상반기 공무직 및 특수운영직군 근평제출
0|이달의중점사항|맞춤형복지 건강검진 지원금 사용 독려(홀수년생) (홀수년생)
2|지출|직책급 업무수행경비
2|지출|유지보수용역비
2|실시|전월 지출증빙서 확인 및 편철
4|점검|안전점검의 날
4|실시|교직원 및 기간제 급여작업(나이스)
4|확인|전월 초과근무내역(나이스/내부결재)
6|실시|교육공무직원 급여작업(나이스)
10|공개|업무추진비 집행내역
10|점검|학교회계 점검의 날 (출납검사)
10|점검|법인카드 사용내역
10|납부|원천징수이행상황신고 및 납부(홈택스 및 위택스)
10|납부|4대보험료 납부
12|지출|신용카드 대금
17|지출|급여
17|신고|일용근로자 근로내용확인신고 (급여지급월의 익월 15일까지)
27|지출|신용카드 대금
27|신청|계약제교원 4대보험 기관부담금 신청
30|등록|취득물품/재산정리
30|실시|상반기 공무직 등 근무성적평정
31|신고|근로소득·사업소득·인적용역 기타소득 간이지급명세서 & 일용근로소득 지급명세서 (지급월 다음달 말일까지 홈택스 신고)
31|신고|방과후강사 (전)월보수액 신고 (노무제공일 다음달 말일까지 토탈서비스 신고)
)"
    if (month = 9)
        return "
(
0|이달의중점사항|[인사(급여관련)] 초과근무통보, 4대보험취득, 부양가족 및 원천공제, 맞춤형복지 기관변경
0|이달의중점사항|[인사(시설관련)] 소방안전관리자 선해임(해당시), 소방계획서 수정, 어린이놀이시설, 승강기안전관리자 변경
0|이달의중점사항|[인사(기타)] 담당자 업무분장(기록물, 안전보건), 업무권한(과제카드, 회계 등) 부여, 비상연락망 정비, 행정정보공동이용 신청(반납)
0|이달의중점사항|기계설비유지관리자 관리주체 변경 신고(학교장 발령시) (학교장 발령시)
0|이달의중점사항|9월 정보공시 입력 및 점검(초등·중등)
0|이달의중점사항|2분기 회계 집행 확인(상품권, 발전기금, 클린재정)
1|지출|직책급 업무수행경비
1|지출|유지보수용역비
1|지출|전월 지출증빙서 확인 및 편철
1|보안|보안교육(신규직원·전입직원)
1|산업안전|안전보건교육(관리대상 신규 현업근로자)
3|시설|안전점검의 날
3|급여|교직원 및 기간제 급여작업(나이스)
3|급여|전월 초과근무내역(나이스/내부결재)
7|급여|교육공무직원 급여작업(나이스)
7|참고/비고|※ 교육공무직원 근속연수 산정
10|지출|업무추진비 집행내역
10|지출|2분기 상품권구매 사용내역
10|발전기금|2분기 발전기금 접수 및 집행내역
10|지출|학교회계 점검의 날 (출납검사)
10|지출|법인카드 사용내역
10|급여|원천징수이행상황신고 및 납부(홈택스 및 위택스)
10|급여|4대보험료 납부
10|급여|4대보험 취득신고(기간제 등)
13|지출|신용카드 대금
17|급여|급여
17|지출|2분기 클린재정 (내부기안)
27|지출|신용카드 대금
30|물품재산|취득물품/재산정리
30|급여|근로소득·사업소득·인적용역 기타소득 간이지급명세서 & 일용근로소득 지급명세서 (지급월 다음달 말일까지 홈택스 신고)
30|급여|방과후강사 (전)월보수액 신고 (노무제공일 다음달 말일까지 토탈서비스 신고)
)"
    if (month = 10)
        return "
(
0|이달의중점사항|하반기 교육기본통계 작성
0|이달의중점사항|하반기 소방훈련(교육)
0|이달의중점사항|10월 정보공시 입력 및 점검(유)
1|지출|직책급 업무수행경비
1|지출|유지보수용역비
1|지출|전월 지출증빙서 확인 및 편철
1|시설|안전점검의 날
1|급여|교직원 및 기간제 급여작업(나이스)
1|급여|전월 초과근무내역(나이스/내부결재)
5|정보공개|하반기 교육기본통계
7|급여|교육공무직원 급여작업(나이스)
8|지출|업무추진비 집행내역
8|지출|학교회계 점검의 날 (출납검사)
8|지출|법인카드 사용내역
12|급여|원천징수이행상황신고 및 납부(홈택스 및 위택스)
12|급여|4대보험료 납부
12|지출|신용카드 대금
15|급여|급여
15|급여|일용근로자 근로내용확인신고 (급여지급월의 익월 15일까지)
27|지출|신용카드 대금
27|급여|계약제교원 4대보험 기관부담금 신청
29|물품재산|취득물품/재산정리
29|급여|근로소득·사업소득·인적용역 기타소득 간이지급명세서 & 일용근로소득 지급명세서 (지급월 다음달 말일까지 홈택스 신고)
29|급여|방과후강사 (전)월보수액 신고 (노무제공일 다음달 말일까지 토탈서비스 신고)
)"
    if (month = 11)
        return "
(
0|이달의중점사항|상시학습 이수(~12월 말) (기한: ~12월 말)
0|이달의중점사항|겨울철 교육시설 안전점검 실시 및 결과 제출
0|이달의중점사항|11월 정보공시 입력 및 점검(초등·중등)
1|지출|직책급 업무수행경비
1|지출|유지보수용역비
1|지출|전월 지출증빙서 확인 및 편철
4|시설|안전점검의 날
4|급여|교직원 및 기간제 급여작업(나이스)
4|급여|전월 초과근무내역(나이스/내부결재)
5|급여|교육공무직원 급여작업(나이스)
5|참고/비고|※ 교육공무직원 근속연수 산정
10|지출|업무추진비 집행내역
10|지출|학교회계 점검의 날 (출납검사)
10|지출|법인카드 사용내역
10|급여|원천징수이행상황신고 및 납부(홈택스 및 위택스)
10|급여|4대보험료 납부
12|지출|신용카드 대금
15|급여|일용근로자 근로내용확인신고 (급여지급월의 익월 15일까지)
17|급여|급여
19|시설|동절기 대비 시설 점검(동파대비 퇴수조치 등)
19|시설|한국교육시설안전원 교육시설공제 정기가입
26|급여|계약제교원 4대보험 기관부담금 신청
29|지출|신용카드 대금
30|예산|학교회계 예산편성기본지침
30|물품재산|취득물품/재산정리
30|신고|근로소득·사업소득·인적용역 기타소득 간이지급명세서 & 일용근로소득 지급명세서 (지급월 다음달 말일까지 홈택스 신고)
30|신고|방과후강사 (전)월보수액 신고 (노무제공일 다음달 말일까지 토탈서비스 신고)
)"
    if (month = 12)
        return "
(
0|이달의중점사항|상시학습 이수 마감(~12월 말) (기한: ~12월 말)
0|이달의중점사항|기록물 이관 교육 실시 및 등록마감
0|이달의중점사항|2028 본예산 연수 및 예산요구서 취합
0|이달의중점사항|지방공무원 근평 실시 및 제출, 휴직자 복무실태 점검
0|이달의중점사항|3분기 회계 집행 확인(상품권, 발전기금, 클린재정)
0|이달의중점사항|2028년도 소방계획수립
0|이달의중점사항|(방학 중 비근무 교육공무직원) 방학 중 근무일 내부결재 및 NEIS 복무 확인
1|지출|직책급 업무수행경비
1|지출|유지보수용역비
1|지출|전월 지출증빙서 확인 및 편철
3|시설|안전점검의 날
3|급여|교직원 및 기간제 급여작업(나이스)
3|급여|전월 초과근무내역(나이스/내부결재)
7|급여|교육공무직원 급여작업(나이스)
10|지출|업무추진비 집행내역
10|지출|3분기 상품권구매 사용내역
10|발전기금|3분기 발전기금 접수 및 집행내역
10|지출|학교회계 점검의 날 (출납검사)
10|지출|법인카드 사용내역
10|급여|원천징수이행상황신고 및 납부(홈택스 및 위택스)
10|급여|4대보험료 납부
13|지출|신용카드 대금
15|급여|일용근로자 근로내용확인신고 (급여지급월의 익월 15일까지)
15|지출|3분기 클린재정 (내부기안)
15|시설|겨울철 교육시설 등 안전점검
17|급여|급여
24|급여|계약제교원 4대보험 기관부담금 신청
28|지출|신용카드 대금
28|세입|하반기 이자수입
31|인사|지방공무원 하반기 근평자료
31|급여|연말정산 교육비 세액공제 자료
31|물품재산|물품수급관리계획수립(공문안내)
31|인사|지방공무원 휴직자 복무실태
31|시설|소방계획서 작성
31|물품재산|취득물품/재산정리
31|급여|근로소득·사업소득·인적용역 기타소득 간이지급명세서 & 일용근로소득 지급명세서 (지급월 다음달 말일까지 홈택스 신고)
31|급여|방과후강사 (전)월보수액 신고 (노무제공일 다음달 말일까지 토탈서비스 신고)
)"
}

SSOK_AdminCalendar_GetScheduleForDate(targetYmd)
{
    global SSOK_AdminCalLoaded, SSOK_AdminCalUseSeoul, SSOK_AdminCalUseBusan, SSOK_AdminCalUseJeonbuk, SSOK_AdminCalUseSejong
    if !RegExMatch(targetYmd, "^\d{8}$")
        targetYmd := A_YYYY . A_MM . A_DD
    if (SSOK_AdminCalUseSejong)
        return SSOK_AdminCalendar_Sejong(targetYmd)
    results := {}, merged := [], seen := {}
    for _, region in [{code:"S", enabled:SSOK_AdminCalUseSeoul}, {code:"B", enabled:SSOK_AdminCalUseBusan}, {code:"J", enabled:SSOK_AdminCalUseJeonbuk}]
    {
        result := {ok:false, events:[], error:""}
        if (!SSOK_AdminCalLoaded || region.enabled)
        {
            html := SSOK_AdminCalendar_DownloadMonth(region.code, targetYmd, error)
            if (html = "")
                result.error := error
            else if (region.code = "S")
                result := SSOK_AdminCalendar_ParseDateSeoul(html, targetYmd)
            else if (region.code = "B")
                result := SSOK_AdminCalendar_ParseDateBusan(html, targetYmd)
            else
                result := SSOK_AdminCalendar_ParseDate(html, targetYmd)
        }
        results[region.code] := result
        SSOK_AdminCalendar_MergeEvents(merged, seen, result.events)
    }
    return {ok:results.S.ok || results.B.ok || results.J.ok, text:SSOK_AdminCalendar_FormatEvents(merged), count:merged.Length()
        , events:merged, seoulEvents:results.S.events, busanEvents:results.B.events, jeonbukEvents:results.J.events
        , seoulError:results.S.error, busanError:results.B.error, jeonbukError:results.J.error}
}

; =========================================================
; 행정업무 달력 -> SSOK 교육정보 -> 우리학교 식단정보 바로가기
; - [MySchool]에 저장된 학교를 우선 사용
; - 학교코드가 없으면 메인 기관명을 정확히 검색하여 자동 연결
; - SSOK 본체의 교육정보 창을 열고 '식단정보' 탭(2번)을 바로 선택
; =========================================================
SSOK_AdminCalendar_OpenMySchoolMealInfo()
{
    ini := SSOK_AdminCalendar_GetIniFile()

    IniRead, orgName, %ini%, MajorTodos, OrgName, __SSOK_EMPTY__
    IniRead, schoolName, %ini%, MySchool, Name, __SSOK_EMPTY__
    IniRead, officeCode, %ini%, MySchool, OfficeCode, __SSOK_EMPTY__
    IniRead, schoolCode, %ini%, MySchool, SchoolCode, __SSOK_EMPTY__
    IniRead, officeName, %ini%, MySchool, OfficeName, __SSOK_EMPTY__
    IniRead, schoolKind, %ini%, MySchool, SchoolKind, __SSOK_EMPTY__
    IniRead, supportOffice, %ini%, MySchool, SupportOffice, __SSOK_EMPTY__
    IniRead, schoolAddress, %ini%, MySchool, Address, __SSOK_EMPTY__

    orgName := Trim(orgName)
    schoolName := Trim(schoolName)
    officeCode := Trim(officeCode)
    schoolCode := Trim(schoolCode)
    officeName := Trim(officeName)
    schoolKind := Trim(schoolKind)
    supportOffice := Trim(supportOffice)
    schoolAddress := Trim(schoolAddress)

    needResolve := (schoolName = "" || schoolName = "__SSOK_EMPTY__"
        || officeCode = "" || officeCode = "__SSOK_EMPTY__"
        || schoolCode = "" || schoolCode = "__SSOK_EMPTY__")

    if (!needResolve && orgName != "" && orgName != "__SSOK_EMPTY__" && schoolName != orgName)
        needResolve := true

    if (needResolve)
    {
        if (orgName = "" || orgName = "__SSOK_EMPTY__")
        {
            MsgBox, 48, SSOK 안내, 메인 화면의 기관명을 먼저 설정해 주세요.
            return false
        }

        exact := SSOK_AdminCalendar_FindExactSchool(orgName)
        cnt := IsObject(exact) ? exact.Length() : 0
        if (cnt != 1)
        {
            MsgBox, 48, SSOK 안내, 현재 기관명과 정확히 일치하는 학교를 찾지 못했습니다.`n`n기관명: %orgName%
            return false
        }

        school := exact[1]
        schoolName := school.schoolName
        officeCode := school.officeCode
        schoolCode := school.schoolCode
        officeName := school.officeName
        schoolKind := school.kind
        supportOffice := school.parentOrg
        schoolAddress := school.address

        IniWrite, %schoolName%, %ini%, MySchool, Name
        IniWrite, %officeCode%, %ini%, MySchool, OfficeCode
        IniWrite, %schoolCode%, %ini%, MySchool, SchoolCode
        IniWrite, %officeName%, %ini%, MySchool, OfficeName
        IniWrite, %schoolKind%, %ini%, MySchool, SchoolKind
        IniWrite, %supportOffice%, %ini%, MySchool, SupportOffice
        IniWrite, %schoolAddress%, %ini%, MySchool, Address
    }

    if (!IsFunc("SSOK_EDU_OpenSchool"))
    {
        MsgBox, 48, SSOK 안내, 이 바로가기는 SSOK 본체의 [교육정보] 기능과 함께 사용할 때 동작합니다.
        return false
    }

    school := {schoolName:schoolName
             , officeCode:officeCode
             , schoolCode:schoolCode
             , officeName:(officeName = "__SSOK_EMPTY__" ? "" : officeName)
             , kind:(schoolKind = "__SSOK_EMPTY__" ? "" : schoolKind)
             , parentOrg:(supportOffice = "__SSOK_EMPTY__" ? "" : supportOffice)
             , address:(schoolAddress = "__SSOK_EMPTY__" ? "" : schoolAddress)
             , homepage:""}

    fn := Func("SSOK_EDU_OpenSchool")
    fn.Call(school)

    ; SSOK 교육정보 창이 만들어진 뒤 두 번째 탭인 '식단정보'를 선택합니다.
    GuiControl, SSOKEDU:Choose, SSOK_EDU_Tab, 2
    if (IsFunc("SSOK_EDU_LoadMeal"))
    {
        fnMeal := Func("SSOK_EDU_LoadMeal")
        fnMeal.Call()
    }
    return true
}

; =========================================================
; 행정업무 달력 -> SSOK 교육정보 -> 우리학교 학사정보 바로가기
; - [MySchool]에 저장된 학교를 우선 사용
; - 학교코드가 없으면 메인 기관명을 정확히 검색하여 자동 연결
; - SSOK 본체의 교육정보 창을 열고 '학사일정' 탭(4번)을 바로 선택
; =========================================================
SSOK_AdminCalendar_OpenMySchoolScheduleInfo()
{
    ini := SSOK_AdminCalendar_GetIniFile()

    IniRead, orgName, %ini%, MajorTodos, OrgName, __SSOK_EMPTY__
    IniRead, schoolName, %ini%, MySchool, Name, __SSOK_EMPTY__
    IniRead, officeCode, %ini%, MySchool, OfficeCode, __SSOK_EMPTY__
    IniRead, schoolCode, %ini%, MySchool, SchoolCode, __SSOK_EMPTY__
    IniRead, officeName, %ini%, MySchool, OfficeName, __SSOK_EMPTY__
    IniRead, schoolKind, %ini%, MySchool, SchoolKind, __SSOK_EMPTY__
    IniRead, supportOffice, %ini%, MySchool, SupportOffice, __SSOK_EMPTY__
    IniRead, schoolAddress, %ini%, MySchool, Address, __SSOK_EMPTY__

    orgName := Trim(orgName)
    schoolName := Trim(schoolName)
    officeCode := Trim(officeCode)
    schoolCode := Trim(schoolCode)
    officeName := Trim(officeName)
    schoolKind := Trim(schoolKind)
    supportOffice := Trim(supportOffice)
    schoolAddress := Trim(schoolAddress)

    needResolve := (schoolName = "" || schoolName = "__SSOK_EMPTY__"
        || officeCode = "" || officeCode = "__SSOK_EMPTY__"
        || schoolCode = "" || schoolCode = "__SSOK_EMPTY__")

    if (!needResolve && orgName != "" && orgName != "__SSOK_EMPTY__" && schoolName != orgName)
        needResolve := true

    if (needResolve)
    {
        if (orgName = "" || orgName = "__SSOK_EMPTY__")
        {
            MsgBox, 48, SSOK 안내, 메인 화면의 기관명을 먼저 설정해 주세요.
            return false
        }

        exact := SSOK_AdminCalendar_FindExactSchool(orgName)
        cnt := IsObject(exact) ? exact.Length() : 0
        if (cnt != 1)
        {
            MsgBox, 48, SSOK 안내, 현재 기관명과 정확히 일치하는 학교를 찾지 못했습니다.`n`n기관명: %orgName%
            return false
        }

        school := exact[1]
        schoolName := school.schoolName
        officeCode := school.officeCode
        schoolCode := school.schoolCode
        officeName := school.officeName
        schoolKind := school.kind
        supportOffice := school.parentOrg
        schoolAddress := school.address

        IniWrite, %schoolName%, %ini%, MySchool, Name
        IniWrite, %officeCode%, %ini%, MySchool, OfficeCode
        IniWrite, %schoolCode%, %ini%, MySchool, SchoolCode
        IniWrite, %officeName%, %ini%, MySchool, OfficeName
        IniWrite, %schoolKind%, %ini%, MySchool, SchoolKind
        IniWrite, %supportOffice%, %ini%, MySchool, SupportOffice
        IniWrite, %schoolAddress%, %ini%, MySchool, Address
    }

    if (!IsFunc("SSOK_EDU_OpenSchool"))
    {
        MsgBox, 48, SSOK 안내, 이 바로가기는 SSOK 본체의 [교육정보] 기능과 함께 사용할 때 동작합니다.
        return false
    }

    school := {schoolName:schoolName
             , officeCode:officeCode
             , schoolCode:schoolCode
             , officeName:(officeName = "__SSOK_EMPTY__" ? "" : officeName)
             , kind:(schoolKind = "__SSOK_EMPTY__" ? "" : schoolKind)
             , parentOrg:(supportOffice = "__SSOK_EMPTY__" ? "" : supportOffice)
             , address:(schoolAddress = "__SSOK_EMPTY__" ? "" : schoolAddress)
             , homepage:""}

    fn := Func("SSOK_EDU_OpenSchool")
    fn.Call(school)

    ; SSOK 교육정보 창이 만들어진 뒤 네 번째 탭인 '학사일정'을 선택합니다.
    GuiControl, SSOKEDU:Choose, SSOK_EDU_Tab, 4
    if (IsFunc("SSOK_EDU_LoadSchedule"))
    {
        fnSchedule := Func("SSOK_EDU_LoadSchedule")
        fnSchedule.Call()
    }
    return true
}

; =========================================================
; 메인 기관명에 연결된 학교의 금주(월~일) 학사일정 - 나이스 OPEN API
; [MySchool]의 교육청코드/학교코드를 우선 사용하고, 없을 때만 기관명을 정확히 검색합니다.
; =========================================================
SSOK_AdminCalendar_GetMySchoolWeekSchedule()
{
    todayYmd := A_YYYY . A_MM . A_DD
    return SSOK_AdminCalendar_GetMySchoolWeekScheduleForDate(todayYmd)
}

SSOK_AdminCalendar_GetMySchoolWeekScheduleForDate(targetYmd)
{
    global SSOK_AdminCalSchoolWeekCacheKey, SSOK_AdminCalSchoolWeekCacheText, SSOK_AdminCalSchoolWeekCacheHasEvents

    ini := SSOK_AdminCalendar_GetIniFile()
    IniRead, orgName, %ini%, MajorTodos, OrgName, __SSOK_EMPTY__
    orgName := Trim(orgName)
    if (orgName = "" || orgName = "__SSOK_EMPTY__")
        return {ok:false, text:""}

    IniRead, savedName, %ini%, MySchool, Name, __SSOK_EMPTY__
    IniRead, officeCode, %ini%, MySchool, OfficeCode, __SSOK_EMPTY__
    IniRead, schoolCode, %ini%, MySchool, SchoolCode, __SSOK_EMPTY__
    savedName := Trim(savedName)
    officeCode := Trim(officeCode)
    schoolCode := Trim(schoolCode)

    ; 기관명이 바뀌었거나 아직 학교코드가 없으면 정확히 같은 학교명을 한 번 자동 검색합니다.
    if (savedName != orgName || officeCode = "" || officeCode = "__SSOK_EMPTY__"
        || schoolCode = "" || schoolCode = "__SSOK_EMPTY__")
    {
        exact := SSOK_AdminCalendar_FindExactSchool(orgName)
        cnt := IsObject(exact) ? exact.Length() : 0
        if (cnt = 1)
        {
            school := exact[1]
            officeCode := school.officeCode
            schoolCode := school.schoolCode
            IniWrite, % school.schoolName, %ini%, MySchool, Name
            IniWrite, % officeCode, %ini%, MySchool, OfficeCode
            IniWrite, % schoolCode, %ini%, MySchool, SchoolCode
            IniWrite, % school.officeName, %ini%, MySchool, OfficeName
            IniWrite, % school.kind, %ini%, MySchool, SchoolKind
            IniWrite, % school.parentOrg, %ini%, MySchool, SupportOffice
            IniWrite, % school.address, %ini%, MySchool, Address
        }
        else if (cnt > 1)
            return {ok:false, text:orgName . ": 동명이교 선택 필요"}
        else
            return {ok:false, text:orgName . ": 나이스 학교정보 없음"}
    }

    SSOK_AdminCalendar_GetWeekRangeForDate(targetYmd, weekFrom, weekTo)
    cacheKey := orgName . "|" . officeCode . "|" . schoolCode . "|" . weekFrom
    if (SSOK_AdminCalSchoolWeekCacheKey = cacheKey && SSOK_AdminCalSchoolWeekCacheText != "")
        return {ok:true, text:SSOK_AdminCalSchoolWeekCacheText, hasEvents:SSOK_AdminCalSchoolWeekCacheHasEvents}

    params := Object("ATPT_OFCDC_SC_CODE", officeCode
                   , "SD_SCHUL_CODE", schoolCode
                   , "AA_FROM_YMD", weekFrom
                   , "AA_TO_YMD", weekTo)
    url := SSOK_AdminCalendar_NeisBuildUrl("SchoolSchedule", params, 100)
    resp := SSOK_AdminCalendar_NeisHttpGet(url)

    if (!resp.ok)
        return {ok:false, text:orgName . ": 학사일정 조회 실패"}

    events := SSOK_AdminCalendar_ParseNeisSchoolSchedule(resp.text)
    hasEvents := IsObject(events) && events.Length() > 0
    if (!hasEvents)
        line := ""
    else
        line := orgName . " 학사일정: " . SSOK_AdminCalendar_FormatSchoolWeekEvents(events)

    SSOK_AdminCalSchoolWeekCacheKey := cacheKey
    SSOK_AdminCalSchoolWeekCacheText := line
    SSOK_AdminCalSchoolWeekCacheHasEvents := hasEvents
    return {ok:true, text:line, hasEvents:hasEvents}
}

; =========================================================
; 메인 기관명에 연결된 학교의 오늘 급식 - 나이스 OPEN API
; 조식/중식/석식 중 실제로 제공되는 급식만 표시합니다.
; =========================================================
SSOK_AdminCalendar_GetMySchoolTodayMeals()
{
    todayYmd := A_YYYY . A_MM . A_DD
    return SSOK_AdminCalendar_GetMySchoolMealsForDate(todayYmd)
}

SSOK_AdminCalendar_GetMySchoolMealsForDate(targetYmd)
{
    global SSOK_AdminCalMealCacheKey, SSOK_AdminCalMealCacheText

    ini := SSOK_AdminCalendar_GetIniFile()
    IniRead, orgName, %ini%, MajorTodos, OrgName, __SSOK_EMPTY__
    orgName := Trim(orgName)
    if (orgName = "" || orgName = "__SSOK_EMPTY__")
        return {ok:false, text:""}

    IniRead, savedName, %ini%, MySchool, Name, __SSOK_EMPTY__
    IniRead, officeCode, %ini%, MySchool, OfficeCode, __SSOK_EMPTY__
    IniRead, schoolCode, %ini%, MySchool, SchoolCode, __SSOK_EMPTY__
    savedName := Trim(savedName)
    officeCode := Trim(officeCode)
    schoolCode := Trim(schoolCode)

    ; 학교코드가 없거나 기관명이 바뀌었으면 정확히 같은 학교명을 자동 검색합니다.
    if (savedName != orgName || officeCode = "" || officeCode = "__SSOK_EMPTY__"
        || schoolCode = "" || schoolCode = "__SSOK_EMPTY__")
    {
        exact := SSOK_AdminCalendar_FindExactSchool(orgName)
        cnt := IsObject(exact) ? exact.Length() : 0
        if (cnt = 1)
        {
            school := exact[1]
            officeCode := school.officeCode
            schoolCode := school.schoolCode
            IniWrite, % school.schoolName, %ini%, MySchool, Name
            IniWrite, % officeCode, %ini%, MySchool, OfficeCode
            IniWrite, % schoolCode, %ini%, MySchool, SchoolCode
            IniWrite, % school.officeName, %ini%, MySchool, OfficeName
            IniWrite, % school.kind, %ini%, MySchool, SchoolKind
            IniWrite, % school.parentOrg, %ini%, MySchool, SupportOffice
            IniWrite, % school.address, %ini%, MySchool, Address
        }
        else
            return {ok:false, text:""}
    }

    if !RegExMatch(targetYmd, "^\d{8}$")
        targetYmd := A_YYYY . A_MM . A_DD
    todayKey := targetYmd
    cacheKey := orgName . "|" . officeCode . "|" . schoolCode . "|" . todayKey
    if (SSOK_AdminCalMealCacheKey = cacheKey)
        return {ok:true, text:SSOK_AdminCalMealCacheText}

    params := Object("ATPT_OFCDC_SC_CODE", officeCode
                   , "SD_SCHUL_CODE", schoolCode
                   , "MLSV_YMD", todayKey)
    url := SSOK_AdminCalendar_NeisBuildUrl("mealServiceDietInfo", params, 20)
    resp := SSOK_AdminCalendar_NeisHttpGet(url)

    if (!resp.ok)
        return {ok:false, text:""}

    meals := SSOK_AdminCalendar_ParseNeisMeals(resp.text)
    line := SSOK_AdminCalendar_FormatTodayMeals(meals)

    SSOK_AdminCalMealCacheKey := cacheKey
    SSOK_AdminCalMealCacheText := line
    return {ok:true, text:line}
}

SSOK_AdminCalendar_ParseNeisMeals(xml)
{
    meals := []
    seen := {}
    try
    {
        dom := ComObjCreate("MSXML2.DOMDocument.6.0")
        dom.async := false
        dom.validateOnParse := false
        dom.resolveExternals := false
        if (!dom.loadXML(xml))
            return meals

        nodes := dom.selectNodes("//*[local-name()='row']")
        Loop, % nodes.length
        {
            row := nodes.item(A_Index - 1)
            mealType := SSOK_AdminCalendar_CleanNeisText(SSOK_AdminCalendar_XmlText(row, "MMEAL_SC_NM"))
            mealCode := SSOK_AdminCalendar_XmlText(row, "MMEAL_SC_CODE")
            dish := SSOK_AdminCalendar_CleanMealText(SSOK_AdminCalendar_XmlText(row, "DDISH_NM"))
            calInfo := SSOK_AdminCalendar_CleanNeisText(SSOK_AdminCalendar_XmlText(row, "CAL_INFO"))
            if (mealType = "" || dish = "")
                continue
            mealDate := SSOK_AdminCalendar_XmlText(row, "MLSV_YMD")
            uniq := mealDate . "|" . mealType . "|" . dish
            if (seen.HasKey(uniq))
                continue
            seen[uniq] := 1
            meals.Push({date:mealDate, mealType:mealType, mealCode:mealCode, dish:dish, calInfo:calInfo})
        }
    }
    catch
    {
        return []
    }
    return meals
}

SSOK_AdminCalendar_CleanMealText(text)
{
    text := RegExReplace(text, "i)<br\s*/?>", " · ")
    text := StrReplace(text, "`r", " ")
    text := StrReplace(text, "`n", " · ")
    text := StrReplace(text, "*", "")
    ; 나이스 급식 메뉴 뒤의 알레르기 번호 표기 (예: 5.6.9.)는 화면에서 제거합니다.
    text := RegExReplace(text, "\(\s*\d+(?:\.\d+)*\.?\s*\)", "")
    text := RegExReplace(text, "\s*·\s*", " · ")
    text := RegExReplace(text, "( · ){2,}", " · ")
    text := RegExReplace(text, "\s+", " ")
    return Trim(text, " ·`t`r`n")
}

SSOK_AdminCalendar_FormatTodayMeals(meals)
{
    if (!IsObject(meals) || meals.Length() < 1)
        return ""

    out := ""
    order := ["조식", "중식", "석식"]

    for _, wanted in order
    {
        for idx, item in meals
        {
            if (item.mealType != wanted)
                continue
            part := wanted . ": " . item.dish
            if (Trim(item.calInfo) != "")
                part .= " · " . Trim(item.calInfo)
            out .= (out = "" ? "" : "`n") . part
        }
    }

    ; 표준 3종 외의 급식 구분이 내려오면 누락하지 않고 뒤에 표시합니다.
    for idx, item in meals
    {
        if (item.mealType = "조식" || item.mealType = "중식" || item.mealType = "석식")
            continue
        part := item.mealType . ": " . item.dish
        if (Trim(item.calInfo) != "")
            part .= " · " . Trim(item.calInfo)
        out .= (out = "" ? "" : "`n") . part
    }
    return out
}

SSOK_AdminCalendar_GetWeekRange(ByRef weekFrom, ByRef weekTo)
{
    todayYmd := A_YYYY . A_MM . A_DD
    SSOK_AdminCalendar_GetWeekRangeForDate(todayYmd, weekFrom, weekTo)
}

SSOK_AdminCalendar_GetWeekRangeForDate(targetYmd, ByRef weekFrom, ByRef weekTo)
{
    if !RegExMatch(targetYmd, "^\d{8}$")
        targetYmd := A_YYYY . A_MM . A_DD

    ts := targetYmd . "000000"
    FormatTime, targetWDay, %ts%, WDay
    targetWDay += 0
    ; WDay: 일=1, 월=2 ... 토=7
    offset := (targetWDay = 1 ? -6 : 2 - targetWDay)
    EnvAdd, ts, %offset%, Days
    weekFrom := SubStr(ts, 1, 8)

    ts2 := ts
    EnvAdd, ts2, 6, Days
    weekTo := SubStr(ts2, 1, 8)
}

SSOK_AdminCalendar_GetNeisApiKey()
{
    ; SSOK4edu 공용 나이스 교육정보 개방 포털 인증키
    return "bdf805328d4546d1a4574fd266f5ae63"
}

SSOK_AdminCalendar_NeisBuildUrl(endpoint, params, pSize := 100)
{
    key := SSOK_AdminCalendar_GetNeisApiKey()
    url := "https://open.neis.go.kr/hub/" . endpoint
        . "?KEY=" . SSOK_Tool_QU_UrlEncode(key)
        . "&Type=xml&pIndex=1&pSize=" . pSize

    if IsObject(params)
    {
        for k, v in params
        {
            v := Trim(v)
            if (v != "")
                url .= "&" . k . "=" . SSOK_Tool_QU_UrlEncode(v)
        }
    }
    return url
}

SSOK_AdminCalendar_NeisHttpGet(url)
{
    out := {ok:false, text:"", status:0}
    try
    {
        http := ComObjCreate("WinHttp.WinHttpRequest.5.1")
        http.SetTimeouts(1500, 3000, 5000, 7000)
        http.Open("GET", url, false)
        http.SetRequestHeader("User-Agent", "SSOK4edu")
        http.Send()
        out.status := http.Status
        if (http.Status = 200)
        {
            out.text := http.ResponseText
            out.ok := true
        }
    }
    catch
    {
        out.ok := false
    }
    return out
}

SSOK_AdminCalendar_FindExactSchool(orgName)
{
    exact := []
    params := Object("SCHUL_NM", orgName)
    url := SSOK_AdminCalendar_NeisBuildUrl("schoolInfo", params, 100)
    resp := SSOK_AdminCalendar_NeisHttpGet(url)
    if (!resp.ok)
        return exact

    rows := SSOK_AdminCalendar_ParseNeisSchools(resp.text)
    if !IsObject(rows)
        return exact

    for idx, item in rows
    {
        if (Trim(item.schoolName) = orgName)
            exact.Push(item)
    }
    return exact
}

SSOK_AdminCalendar_ParseNeisSchools(xml)
{
    results := []
    seen := {}
    try
    {
        dom := ComObjCreate("MSXML2.DOMDocument.6.0")
        dom.async := false
        dom.validateOnParse := false
        dom.resolveExternals := false
        if (!dom.loadXML(xml))
            return results

        nodes := dom.selectNodes("//*[local-name()='row']")
        Loop, % nodes.length
        {
            row := nodes.item(A_Index - 1)
            schoolName := SSOK_AdminCalendar_XmlText(row, "SCHUL_NM")
            officeCode := SSOK_AdminCalendar_XmlText(row, "ATPT_OFCDC_SC_CODE")
            schoolCode := SSOK_AdminCalendar_XmlText(row, "SD_SCHUL_CODE")
            if (schoolName = "" || officeCode = "" || schoolCode = "")
                continue

            uniq := officeCode . "|" . schoolCode
            if (seen.HasKey(uniq))
                continue
            seen[uniq] := 1

            results.Push({schoolName:SSOK_AdminCalendar_CleanNeisText(schoolName)
                        , officeCode:officeCode
                        , schoolCode:schoolCode
                        , officeName:SSOK_AdminCalendar_CleanNeisText(SSOK_AdminCalendar_XmlText(row, "ATPT_OFCDC_SC_NM"))
                        , kind:SSOK_AdminCalendar_CleanNeisText(SSOK_AdminCalendar_XmlText(row, "SCHUL_KND_SC_NM"))
                        , parentOrg:SSOK_AdminCalendar_CleanNeisText(SSOK_AdminCalendar_XmlText(row, "JU_ORG_NM"))
                        , address:SSOK_AdminCalendar_CleanNeisText(SSOK_AdminCalendar_XmlText(row, "ORG_RDNMA"))})
        }
    }
    catch
    {
        return []
    }
    return results
}

SSOK_AdminCalendar_ParseNeisSchoolSchedule(xml)
{
    events := []
    seen := {}
    try
    {
        dom := ComObjCreate("MSXML2.DOMDocument.6.0")
        dom.async := false
        dom.validateOnParse := false
        dom.resolveExternals := false
        if (!dom.loadXML(xml))
            return events

        nodes := dom.selectNodes("//*[local-name()='row']")
        Loop, % nodes.length
        {
            row := nodes.item(A_Index - 1)
            date := SSOK_AdminCalendar_XmlText(row, "AA_YMD")
            name := SSOK_AdminCalendar_CleanNeisText(SSOK_AdminCalendar_XmlText(row, "EVENT_NM"))
            ; 토요휴업일만 제외합니다. 재량휴업일과 다른 토요일 행사는 유지합니다.
            if (RegExReplace(name, "\s+", "") = "토요휴업일")
                continue
            if (date = "" || name = "")
                continue
            uniq := date . "|" . name
            if (seen.HasKey(uniq))
                continue
            seen[uniq] := 1
            events.Push({date:date, name:name})
        }
    }
    catch
    {
        return []
    }
    return events
}

SSOK_AdminCalendar_XmlText(parent, tagName)
{
    if (!IsObject(parent) || tagName = "")
        return ""
    try
    {
        node := parent.selectSingleNode(".//*[local-name()='" . tagName . "']")
        if IsObject(node)
            return Trim(node.text)

}
    catch
    {
    }
    return ""
}

SSOK_AdminCalendar_CleanNeisText(text)
{
    text := StrReplace(text, "`r", " ")
    text := StrReplace(text, "`n", " ")
    text := RegExReplace(text, "\s+", " ")
    return Trim(text)
}

SSOK_AdminCalendar_FormatSchoolWeekEvents(events)
{
    if !IsObject(events)
        return "금주 학사일정 없음"

    parts := []
    total := events.Length()
    maxShow := 4

    for idx, item in events
    {
        if (idx > maxShow)
            break
        dateText := SSOK_AdminCalendar_FormatShortDateDay(item.date)
        parts.Push(dateText . " " . item.name)
    }

    out := ""
    for idx, item in parts
        out .= (out != "" ? " · " : "") . item

    if (total > maxShow)
        out .= " · 외 " . (total - maxShow) . "건"

    ; 한 줄 표시를 유지하기 위해 지나치게 긴 문구만 끝에서 줄입니다.
    if (StrLen(out) > 115)
        out := SubStr(out, 1, 112) . "..."
    return out
}

SSOK_AdminCalendar_FormatShortDateDay(ymd)
{
    d := RegExReplace(Trim(ymd), "[^0-9]", "")
    if (StrLen(d) != 8)
        return ymd

    m := SubStr(d, 5, 2) + 0
    day := SubStr(d, 7, 2) + 0
    wd := SSOK_AdminCalendar_DayName(d)
    return m . "/" . day . "(" . wd . ")"
}

SSOK_AdminCalendar_DayName(ymd)
{
    ts := ymd . "000000"
    FormatTime, wd, %ts%, ddd
    if (wd = "Mon" || InStr(wd, "월"))
        return "월"
    if (wd = "Tue" || InStr(wd, "화"))
        return "화"
    if (wd = "Wed" || InStr(wd, "수"))
        return "수"
    if (wd = "Thu" || InStr(wd, "목"))
        return "목"
    if (wd = "Fri" || InStr(wd, "금"))
        return "금"
    if (wd = "Sat" || InStr(wd, "토"))
        return "토"
    if (wd = "Sun" || InStr(wd, "일"))
        return "일"
    return wd
}

; =========================================================
; 행정업무달력 선택 월 페이지 자동 탐색
; 기본 URL이 항상 '현재 월'만 내려주는 경우를 보완합니다.
; 현재 HTML에서 날짜/월 파라미터명을 우선 찾고,
; 일반적으로 쓰는 연월 파라미터를 GET/POST로 순차 시도합니다.
; =========================================================
SSOK_AdminCalendar_HttpText(method, url, body := "", ByRef error := "")
{
    error := ""
    ; Retry temporary DNS/connection failures during the first morning request.
    Loop, 3
    {
        try
        {
            req := ComObjCreate("WinHttp.WinHttpRequest.5.1")
            req.SetTimeouts(4000, 3000, 2600, 3200)
            req.Open(method, url, false)
            req.SetRequestHeader("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) SSOK/1.0")
            req.SetRequestHeader("Accept-Language", "ko-KR,ko;q=0.9")
            if (method = "POST")
                req.SetRequestHeader("Content-Type", "application/x-www-form-urlencoded; charset=UTF-8")
            req.Send(body)

            if (req.Status < 200 || req.Status >= 400)
            {
                error := "HTTP " . req.Status
                return ""
            }

            htmlUtf8 := SSOK_AdminCalendar_ResponseBodyToUtf8(req.ResponseBody)
            error := ""
            if (htmlUtf8 != "")
                return htmlUtf8
            return req.ResponseText . ""
        }
        catch e
        {
            error := e.Message
            temporary := RegExMatch(error, "i)80072(EE7|EE2|EFD|EFE)")
            if (!temporary)
                return ""
            if (A_Index = 3)
            {
                error := "인터넷 연결 또는 서버 주소 확인이 지연되어 조회하지 못했습니다. 잠시 후 날짜를 다시 선택해 주세요."
                return ""
            }
            delay := A_Index * 1500
            Sleep, %delay%
        }
    }
    return ""
}

SSOK_AdminCalendar_PageIsTargetMonth(html, targetYmd, siteCode)
{
    if !RegExMatch(targetYmd, "^\d{8}$")
        return false
    y := SubStr(targetYmd, 1, 4)
    m := SubStr(targetYmd, 5, 2)
    if (siteCode = "B")
    {
        if !RegExMatch(html, "is)<p\b[^>]*class\s*=\s*[""']date[""'][^>]*>(.*?)</p>", heading)
            return false
        title := RegExReplace(heading1, "is)<a\b.*?</a>", "")
        title := RegExReplace(title, "is)<[^>]+>|\s+", "")
        return title = y . "." . m && InStr(html, "calendar_list_tb")
    }
    if (siteCode = "J")
    {
        ; <em>2026</em>.<strong>10</strong>처럼 태그로 나뉜 실제 달력 제목만 확인합니다.
        if !RegExMatch(html, "is)<p\b[^>]*class\s*=\s*[""']month[""'][^>]*>(.*?)</p>", heading)
            return false
        title := RegExReplace(heading1, "is)<button\b.*?</button>", "")
        title := RegExReplace(title, "is)<[^>]+>|\s+", "")
        return (title = y . "." . m)
    }
    return RegExMatch(html, "is)<strong\b[^>]*>\s*" . y . "-" . m . "\s*</strong>")
        && RegExMatch(html, "i)<ul\b[^>]*class\s*=\s*[""']calendar[""']")
}

SSOK_AdminCalendar_FindMonthPage(baseUrl, seedHtml, targetYmd, siteCode, ByRef error := "")
{
    error := ""

    y := SubStr(targetYmd, 1, 4)
    m2 := SubStr(targetYmd, 5, 2)
    ym := y . m2
    ymDash := y . "-" . m2
    ymd := targetYmd
    ymdDash := y . "-" . m2 . "-" . SubStr(targetYmd, 7, 2)

    ; -----------------------------------------------------
    ; 0) 실제 페이지의 달력 form을 통째로 복제해서 선택 월을 제출
    ;    (boardId/menuCd/hidden 필드가 함께 필요한 사이트 대응)
    ; -----------------------------------------------------
    formHtml := SSOK_AdminCalendar_TryCalendarForms(baseUrl, seedHtml, targetYmd, siteCode, formErr)
    if (formHtml != "")
        return formHtml

    ; -----------------------------------------------------
    ; 1) HTML 안에 목표 월이 들어간 직접 링크가 있으면 최우선
    ; -----------------------------------------------------
    directUrl := SSOK_AdminCalendar_FindDirectMonthUrl(seedHtml, baseUrl, targetYmd)
    if (directUrl != "")
    {
        html := SSOK_AdminCalendar_HttpText("GET", directUrl, "", reqErr)
        if (html != "" && SSOK_AdminCalendar_PageIsTargetMonth(html, targetYmd, siteCode))
            return html
    }

    ; -----------------------------------------------------
    ; 2) 현재 페이지 소스에 실제로 쓰인 날짜 관련 파라미터명을 자동 추출
    ; -----------------------------------------------------
    keys := SSOK_AdminCalendar_FindDateKeys(seedHtml)

    ; 가능성이 높은 이름은 앞쪽에 추가
    preferred := ["searchYm","searchYM","searchMonth","searchDate","searchYmd"
        ,"schdulYm","schdlYm","scheduleYm","calendarYm","calYm","currYm","currentYm"
        ,"yyyymm","yearMonth","ym","monthDate","viewDate","date"]

    for _, k in preferred
        SSOK_AdminCalendar_ArrayAddUnique(keys, k)

    ; 이름에 따라 가장 가능성 높은 값 형식을 먼저 시도
    for _, key in keys
    {
        keyLow := key
        StringLower, keyLow, keyLow

        vals := []
        if (InStr(keyLow, "ymd") || InStr(keyLow, "date"))
        {
            vals.Push(ymdDash)
            vals.Push(ymd)
            vals.Push(ym)
        }
        else
        {
            vals.Push(ym)
            vals.Push(ymDash)
            vals.Push(ymdDash)
        }

        for _, val in vals
        {
            pair := SSOK_AdminCalendar_UrlEncode(key) . "=" . SSOK_AdminCalendar_UrlEncode(val)

            testUrl := SSOK_AdminCalendar_AddQuery(baseUrl, pair)
            html := SSOK_AdminCalendar_HttpText("GET", testUrl, "", reqErr)
            if (html != "" && SSOK_AdminCalendar_PageIsTargetMonth(html, targetYmd, siteCode))
                return html

            html := SSOK_AdminCalendar_HttpText("POST", baseUrl, pair, reqErr)
            if (html != "" && SSOK_AdminCalendar_PageIsTargetMonth(html, targetYmd, siteCode))
                return html
        }
    }

    ; -----------------------------------------------------
    ; 3) 연도/월을 따로 받는 방식
    ; -----------------------------------------------------
    pairs := []
    pairs.Push("year=" . y . "&month=" . m2)
    pairs.Push("searchYear=" . y . "&searchMonth=" . m2)
    pairs.Push("srchYear=" . y . "&srchMonth=" . m2)
    pairs.Push("schdlYear=" . y . "&schdlMonth=" . m2)
    pairs.Push("schdulYear=" . y . "&schdulMonth=" . m2)
    pairs.Push("calYear=" . y . "&calMonth=" . m2)
    pairs.Push("yyyy=" . y . "&mm=" . m2)

    for _, pair in pairs
    {
        testUrl := SSOK_AdminCalendar_AddQuery(baseUrl, pair)
        html := SSOK_AdminCalendar_HttpText("GET", testUrl, "", reqErr)
        if (html != "" && SSOK_AdminCalendar_PageIsTargetMonth(html, targetYmd, siteCode))
            return html

        html := SSOK_AdminCalendar_HttpText("POST", baseUrl, pair, reqErr)
        if (html != "" && SSOK_AdminCalendar_PageIsTargetMonth(html, targetYmd, siteCode))
            return html
    }

    error := "선택한 월(" . ymDash . ")의 페이지를 서버에서 찾지 못했습니다."
    return ""
}

SSOK_AdminCalendar_FindDateKeys(html)
{
    out := []
    seen := {}

    ; input/select 이름 중 날짜/월/달력 계열을 자동 수집
    pos := 1
    while (pos := RegExMatch(html, "is)<(?:input|select)\b[^>]*\bname\s*=\s*[""']([^""']+)[""'][^>]*>", m, pos))
    {
        key := Trim(m1)
        keyLow := key
        StringLower, keyLow, keyLow

        if (InStr(keyLow, "date") || InStr(keyLow, "month") || InStr(keyLow, "year")
            || InStr(keyLow, "ym") || InStr(keyLow, "cal") || InStr(keyLow, "schd"))
        {
            if (!seen.HasKey(key))
            {
                seen[key] := true
                out.Push(key)
            }
        }

        pos += StrLen(m)
    }

    ; 현재 값 자체가 YYYYMM / YYYY-MM / YYYY-MM-DD 형태인 input도 후보로 포함
    pos := 1
    while (pos := RegExMatch(html, "is)<input\b[^>]*>", t, pos))
    {
        name := SSOK_AdminCalendar_GetHtmlAttr(t, "name")
        value := SSOK_AdminCalendar_GetHtmlAttr(t, "value")
        if (name != "" && RegExMatch(Trim(value), "^20\d{2}[-./]?\d{2}(?:[-./]?\d{2})?$"))
        {
            if (!seen.HasKey(name))
            {
                seen[name] := true
                out.Push(name)
            }
        }
        pos += StrLen(t)
    }

    ; document.form.field.value = ... / document.getElementById(...).value = ...
    pos := 1
    while (pos := RegExMatch(html, "i)(?:document\.[A-Za-z0-9_]+\.)?([A-Za-z_][A-Za-z0-9_]*)\.value\s*=", m, pos))
    {
        key := Trim(m1)
        keyLow := key
        StringLower, keyLow, keyLow
        if (InStr(keyLow, "date") || InStr(keyLow, "month") || InStr(keyLow, "year")
            || InStr(keyLow, "ym") || InStr(keyLow, "cal") || InStr(keyLow, "schd"))
        {
            if (!seen.HasKey(key))
            {
                seen[key] := true
                out.Push(key)
            }
        }
        pos += StrLen(m)
    }

    ; jQuery $('...').val(...) 형태에서 id/name 후보 수집
    pos := 1
    while (pos := RegExMatch(html, "i)\$\(\s*[""'][#]?([A-Za-z_][A-Za-z0-9_-]*)[""']\s*\)\.val\s*\(", m, pos))
    {
        key := Trim(m1)
        keyLow := key
        StringLower, keyLow, keyLow
        if (InStr(keyLow, "date") || InStr(keyLow, "month") || InStr(keyLow, "year")
            || InStr(keyLow, "ym") || InStr(keyLow, "cal") || InStr(keyLow, "schd"))
        {
            if (!seen.HasKey(key))
            {
                seen[key] := true
                out.Push(key)
            }
        }
        pos += StrLen(m)
    }

    ; 자바스크립트 객체/변수의 날짜 키도 수집
    pos := 1
    while (pos := RegExMatch(html, "i)([A-Za-z_][A-Za-z0-9_]*)\s*[:=]\s*[""']20\d{2}[-./]?\d{2}(?:[-./]?\d{2})?[""']", m, pos))
    {
        key := Trim(m1)
        keyLow := key
        StringLower, keyLow, keyLow

        if (InStr(keyLow, "date") || InStr(keyLow, "month") || InStr(keyLow, "year")
            || InStr(keyLow, "ym") || InStr(keyLow, "cal") || InStr(keyLow, "schd"))
        {
            if (!seen.HasKey(key))
            {
                seen[key] := true
                out.Push(key)
            }
        }

        pos += StrLen(m)
    }

    return out
}

SSOK_AdminCalendar_ArrayAddUnique(ByRef arr, value)
{
    if (!IsObject(arr))
        arr := []

    for _, old in arr
    {
        if (old = value)
            return
    }
    arr.Push(value)
}

SSOK_AdminCalendar_FindDirectMonthUrl(html, baseUrl, targetYmd)
{
    y := SubStr(targetYmd, 1, 4)
    m2 := SubStr(targetYmd, 5, 2)

    tokens := [y . m2, y . "-" . m2, y . "." . m2]

    for _, token in tokens
    {
        safe := RegExReplace(token, "([\.\-\+\*\?\[\]\(\)\{\}\^\$\|\\])", "\$1")

        ; href / data-url 등 속성에서 목표 월이 들어간 URL 찾기
        pos := 1
        pat := "is)(?:href|data-url|data-href)\s*=\s*[""']([^""']*" . safe . "[^""']*)[""']"
        while (pos := RegExMatch(html, pat, m, pos))
        {
            href := Trim(m1)
            href := StrReplace(href, "&amp;", "&")
            href := StrReplace(href, "&#38;", "&")

            if (href != "" && href != "#" && !InStr(href, "javascript:"))
                return SSOK_AdminCalendar_AbsoluteUrl(baseUrl, href)

            pos += StrLen(m)
        }

        ; 스크립트 안의 완성 URL 문자열도 확인
        pos := 1
        pat2 := "is)[""']([^""']*\.do\?[^""']*" . safe . "[^""']*)[""']"
        while (pos := RegExMatch(html, pat2, m2u, pos))
        {
            href := Trim(m2u1)
            href := StrReplace(href, "&amp;", "&")
            if (href != "")
                return SSOK_AdminCalendar_AbsoluteUrl(baseUrl, href)
            pos += StrLen(m2u)
        }
    }

    return ""
}

SSOK_AdminCalendar_AddQuery(url, query)
{
    return url . (InStr(url, "?") ? "&" : "?") . query
}

SSOK_AdminCalendar_AbsoluteUrl(baseUrl, href)
{
    if RegExMatch(href, "i)^https?://")
        return href

    if (SubStr(href, 1, 2) = "//")
        return "https:" . href

    if !RegExMatch(baseUrl, "i)^(https?://[^/]+)", m)
        return href

    root := m1

    if (SubStr(href, 1, 1) = "/")
        return root . href

    clean := RegExReplace(baseUrl, "[?#].*$", "")
    clean := RegExReplace(clean, "[^/]*$", "")
    return clean . href
}

SSOK_AdminCalendar_UrlEncode(text)
{
    size := StrPut(text, "UTF-8")
    VarSetCapacity(buf, size, 0)
    len := StrPut(text, &buf, size, "UTF-8") - 1
    out := ""

    Loop, %len%
    {
        ch := NumGet(buf, A_Index - 1, "UChar")
        if ((ch >= 0x30 && ch <= 0x39) || (ch >= 0x41 && ch <= 0x5A)
            || (ch >= 0x61 && ch <= 0x7A) || ch = 0x2D || ch = 0x2E
            || ch = 0x5F || ch = 0x7E)
            out .= Chr(ch)
        else
            out .= "%" . Format("{:02X}", ch)
    }

    return out
}


; ---------------------------------------------------------
; 달력 form 전체 제출 방식
; ---------------------------------------------------------
SSOK_AdminCalendar_TryCalendarForms(baseUrl, html, targetYmd, siteCode, ByRef error := "")
{
    error := ""
    y := SubStr(targetYmd, 1, 4)
    m2 := SubStr(targetYmd, 5, 2)
    ym := y . m2
    ymDash := y . "-" . m2
    ymd := targetYmd
    ymdDash := y . "-" . m2 . "-" . SubStr(targetYmd, 7, 2)

    formFound := false
    pos := 1

    while (pos := RegExMatch(html, "is)<form\b([^>]*)>(.*?)</form>", fm, pos))
    {
        attrs := fm1
        body := fm2
        whole := fm

        ; 달력/이전달/다음달/학교급별 일정과 관련된 form을 우선 처리
        if (!InStr(body, "다음달") && !InStr(body, "이전달")
            && !InStr(body, "행정달력") && !InStr(body, "학교급별 일정")
            && !InStr(body, "calendar") && !InStr(body, "Calendar"))
        {
            pos += StrLen(fm)
            continue
        }

        formFound := true
        action := SSOK_AdminCalendar_GetHtmlAttr("<form " . attrs . ">", "action")
        method := SSOK_AdminCalendar_GetHtmlAttr("<form " . attrs . ">", "method")
        StringUpper, method, method
        if (method != "POST")
            method := "GET"

        if (action = "")
            action := baseUrl
        else
            action := SSOK_AdminCalendar_AbsoluteUrl(baseUrl, action)

        params := SSOK_AdminCalendar_ParseFormInputs(whole)
        SSOK_AdminCalendar_MergeUrlQueryIntoMap(baseUrl, params)

        keys := SSOK_AdminCalendar_FindDateKeys(whole)
        for k, v in params
        {
            v2 := Trim(v)
            if RegExMatch(v2, "^20\d{2}[-./]?\d{2}(?:[-./]?\d{2})?$")
                SSOK_AdminCalendar_ArrayAddUnique(keys, k)
        }

        preferred := ["searchYm","searchYM","searchMonth","searchDate","searchYmd"
            ,"schdulYm","schdlYm","scheduleYm","calendarYm","calYm","currYm","currentYm"
            ,"yyyymm","yearMonth","ym","monthDate","viewDate","date","calendarDate","schdulDate"]

        for _, k in preferred
            SSOK_AdminCalendar_ArrayAddUnique(keys, k)

        for _, key in keys
        {
            keyLow := key
            StringLower, keyLow, keyLow
            vals := []

            if (InStr(keyLow, "ymd") || InStr(keyLow, "date"))
            {
                vals.Push(ymdDash)
                vals.Push(ymd)
                vals.Push(ymDash)
                vals.Push(ym)
            }
            else
            {
                vals.Push(ym)
                vals.Push(ymDash)
                vals.Push(ymdDash)
                vals.Push(ymd)
            }

            for _, val in vals
            {
                data := SSOK_AdminCalendar_BuildFormData(params, key, val)

                ; form method 우선
                if (method = "POST")
                    resp := SSOK_AdminCalendar_HttpText("POST", action, data, reqErr)
                else
                    resp := SSOK_AdminCalendar_HttpText("GET", SSOK_AdminCalendar_AddQuery(action, data), "", reqErr)

                if (resp != "" && SSOK_AdminCalendar_PageIsTargetMonth(resp, targetYmd, siteCode))
                    return resp

                ; 사이트 구현 차이 대비 GET/POST 반대 방식도 한 번 시도
                if (method = "POST")
                    resp := SSOK_AdminCalendar_HttpText("GET", SSOK_AdminCalendar_AddQuery(action, data), "", reqErr)
                else
                    resp := SSOK_AdminCalendar_HttpText("POST", action, data, reqErr)

                if (resp != "" && SSOK_AdminCalendar_PageIsTargetMonth(resp, targetYmd, siteCode))
                    return resp
            }
        }

        pos += StrLen(fm)
    }

    if (!formFound)
        error := "달력 form을 찾지 못했습니다."
    else
        error := "달력 form 제출로 선택 월을 찾지 못했습니다."
    return ""
}

SSOK_AdminCalendar_ParseFormInputs(formHtml)
{
    params := {}
    pos := 1

    while (pos := RegExMatch(formHtml, "is)<input\b[^>]*>", tag, pos))
    {
        inputTag := tag
        name := SSOK_AdminCalendar_GetHtmlAttr(inputTag, "name")
        value := SSOK_AdminCalendar_GetHtmlAttr(inputTag, "value")
        type := SSOK_AdminCalendar_GetHtmlAttr(inputTag, "type")
        StringLower, type, type

        if (name != "" && type != "submit" && type != "button" && type != "image"
            && type != "file" && type != "reset")
        {
            ; checkbox/radio는 checked일 때만 전송
            if ((type = "checkbox" || type = "radio") && !RegExMatch(inputTag, "i)\bchecked(?:\s*=\s*[""'][^""']*[""'])?"))
            {
                pos += StrLen(tag)
                continue
            }
            params[name] := value
        }

        pos += StrLen(tag)
    }

    ; select의 현재 선택값도 포함
    pos := 1
    while (pos := RegExMatch(formHtml, "is)<select\b([^>]*)>(.*?)</select>", sm, pos))
    {
        selTag := "<select " . sm1 . ">"
        name := SSOK_AdminCalendar_GetHtmlAttr(selTag, "name")
        if (name != "")
        {
            value := ""
            if RegExMatch(sm2, "is)<option\b[^>]*\bselected\b[^>]*>", om)
                value := SSOK_AdminCalendar_GetHtmlAttr(om, "value")
            else if RegExMatch(sm2, "is)<option\b[^>]*>", om)
                value := SSOK_AdminCalendar_GetHtmlAttr(om, "value")
            params[name] := value
        }
        pos += StrLen(sm)
    }

    return params
}

SSOK_AdminCalendar_GetHtmlAttr(tag, attrName)
{
    safe := RegExReplace(attrName, "([\\.^$|?*+(){}\[\]])", "\\$1")

    if RegExMatch(tag, "is)\b" . safe . "\s*=\s*[""']([^""']*)[""']", m)
        return m1
    if RegExMatch(tag, "is)\b" . safe . "\s*=\s*([^\s>]+)", m)
        return m1
    return ""
}

SSOK_AdminCalendar_MergeUrlQueryIntoMap(url, ByRef params)
{
    qPos := InStr(url, "?")
    if (!qPos)
        return

    query := SubStr(url, qPos + 1)
    hashPos := InStr(query, "#")
    if (hashPos)
        query := SubStr(query, 1, hashPos - 1)

    Loop, Parse, query, &
    {
        pair := A_LoopField
        eq := InStr(pair, "=")
        if (eq)
        {
            k := SubStr(pair, 1, eq - 1)
            v := SubStr(pair, eq + 1)
        }
        else
        {
            k := pair
            v := ""
        }

        if (k != "" && !params.HasKey(k))
            params[k] := v
    }
}

SSOK_AdminCalendar_BuildFormData(params, overrideKey := "", overrideValue := "")
{
    out := ""
    usedOverride := false

    for k, v in params
    {
        if (k = overrideKey)
        {
            v := overrideValue
            usedOverride := true
        }

        part := SSOK_AdminCalendar_UrlEncode(k) . "=" . SSOK_AdminCalendar_UrlEncode(v)
        out .= (out = "" ? "" : "&") . part
    }

    if (overrideKey != "" && !usedOverride)
    {
        part := SSOK_AdminCalendar_UrlEncode(overrideKey) . "=" . SSOK_AdminCalendar_UrlEncode(overrideValue)
        out .= (out = "" ? "" : "&") . part
    }

    return out
}

SSOK_AdminCalendar_GetSeoulUrl()
{
    return "https://baro.sen.go.kr/"
}

SSOK_AdminCalendar_DownloadSeoulHtml(ByRef error, targetYmd := "")
{
    return SSOK_AdminCalendar_DownloadMonth("S", targetYmd, error)
}

SSOK_AdminCalendar_ParseTodaySeoul(html)
{
    todayYmd := A_YYYY . A_MM . A_DD
    return SSOK_AdminCalendar_ParseDateSeoul(html, todayYmd)
}

SSOK_AdminCalendar_ParseDateSeoul(html, targetYmd)
{
    if !RegExMatch(targetYmd, "^\d{8}$")
        targetYmd := A_YYYY . A_MM . A_DD

    dateText := SubStr(targetYmd, 1, 4) . "-" . SubStr(targetYmd, 5, 2) . "-" . SubStr(targetYmd, 7, 2)
    targetMonth := SubStr(targetYmd, 1, 4) . "-" . SubStr(targetYmd, 5, 2)
    plain := SSOK_AdminCalendar_HtmlToLines(html)

    if !SSOK_AdminCalendar_PageIsTargetMonth(html, targetYmd, "S")
        return {ok:false, text:"", count:0, error:"선택한 월의 서울교육청 일정을 현재 페이지에서 찾지 못했습니다.", events:[]}

    lines := StrSplit(plain, "`n")
    events := []
    seen := {}
    foundDate := false

    for i, line in lines
    {
        if (Trim(line) != dateText)
            continue

        foundDate := true

        Loop, 100
        {
            idx := i + A_Index
            if (idx > lines.Length())
                break

            item := Trim(lines[idx])
            if (item = "")
                continue

            ; 다음 날짜 또는 다른 학교급 블록으로 넘어가면 현재 날짜 블록 종료
            if RegExMatch(item, "^20\d{2}-\d{2}-\d{2}$")
                break
            if (item = "유" || item = "초" || item = "중" || item = "고")
                break
            if RegExMatch(item, "^\d{1,2}$")
                break
            if (InStr(item, "학교급별 일정") || InStr(item, "개인정보처리방침"))
                break
            if (item = "유치원" || item = "초등학교" || item = "중학교" || item = "고등학교"
                || item = "업무일정표" || item = "나의 일정")
                continue

            item := SSOK_AdminCalendar_CleanText(item)
            if (item = "" || item = "일정 닫기" || seen.HasKey(item))
                continue

            seen[item] := true
            events.Push(item)
        }
    }

    ; 해당 날짜가 달력에는 존재하지만 일정이 없으면 정상 빈칸
    if (!foundDate)
        return {ok:true, text:"", count:0, error:"", events:[]}

    out := SSOK_AdminCalendar_FormatEvents(events)
    return {ok:true, text:out, count:events.Length(), error:"", events:events}
}

SSOK_AdminCalendar_HtmlToLines(fragment)
{
    s := fragment . ""
    s := RegExReplace(s, "is)<br\s*/?>", "`n")
    s := RegExReplace(s, "is)</(?:p|div|li|td|tr|a|span|button|h[1-6])\s*>", "`n")
    s := RegExReplace(s, "is)<[^>]+>", " ")

    s := StrReplace(s, "&nbsp;", " ")
    s := StrReplace(s, "&#160;", " ")
    s := StrReplace(s, "&amp;", "&")
    s := StrReplace(s, "&lt;", "<")
    s := StrReplace(s, "&gt;", ">")
    s := StrReplace(s, "&quot;", Chr(34))
    s := StrReplace(s, "&#39;", "'")
    s := StrReplace(s, "`r", "")
    s := RegExReplace(s, "[ `t]+", " ")
    s := RegExReplace(s, " *`n *", "`n")
    s := RegExReplace(s, "`n{2,}", "`n")
    return Trim(s)
}

SSOK_AdminCalendar_MergeEvents(ByRef merged, ByRef seen, events)
{
    if (!IsObject(events))
        return

    for _, item in events
    {
        item := SSOK_AdminCalendar_CleanText(item)
        if (item = "일정 닫기")
            continue
        if (item = "" || seen.HasKey(item))
            continue
        seen[item] := true
        merged.Push(item)
    }
}

SSOK_AdminCalendar_FormatEvents(events)
{
    if (!IsObject(events) || !events.Length())
        return ""

    out := ""
    maxShow := events.Length() > 6 ? 6 : events.Length()
    Loop, %maxShow%
        out .= (out = "" ? "" : "`n") . "- " . events[A_Index]

    if (events.Length() > maxShow)
        out .= "`n- 외 " . (events.Length() - maxShow) . "건"
    if (StrLen(out) > 900)
        out := SubStr(out, 1, 897) . "..."
    return out
}

SSOK_AdminCalendar_FormatEventsAll(events)
{
    if (!IsObject(events) || !events.Length())
        return ""

    out := ""
    seen := {}
    for _, item in events
    {
        item := Trim(SSOK_AdminCalendar_CleanText(item), " `t`r`n")
        if (item = "" || item = "일정 닫기" || seen.HasKey(item))
            continue
        seen[item] := true
        out .= (out = "" ? "" : "`n") . "· " . item
    }
    return out
}

SSOK_AdminCalendar_GetUrl()
{
    return "https://www.jbe.go.kr/board/list.jbe?boardId=BBS_0000084&contentsSid=335&cpath=%2Fsupport&menuCd=DOM_000000106002001000"
}

SSOK_AdminCalendar_DownloadHtml(ByRef error, targetYmd := "")
{
    return SSOK_AdminCalendar_DownloadMonth("J", targetYmd, error)
}

; 실제 홈페이지의 월 이동 요청을 사용합니다. 추측 파라미터 탐색은 하지 않습니다.
SSOK_AdminCalendar_DownloadMonth(siteCode, targetYmd, ByRef error)
{
    static pages := {}
    error := ""
    if !RegExMatch(targetYmd, "^\d{8}$")
        targetYmd := A_YYYY . A_MM . A_DD
    ym := SubStr(targetYmd, 1, 6)
    key := siteCode . "|" . ym
    if (pages.HasKey(key) && A_TickCount >= pages[key].tick && A_TickCount - pages[key].tick < 900000)
        return pages[key].html

    y := SubStr(ym, 1, 4)
    m := SubStr(ym, 5, 2)
    if (siteCode = "S")
    {
        body := "schedule_year=" . y . "&schedule_month=" . m . "&searchKeyword=" . ym . "&sch_school=CD1602"
        html := SSOK_AdminCalendar_HttpText("POST", "https://baro.sen.go.kr/fus/main/mainScheduleCal0010f.do", body, error)
    }
    else if (siteCode = "B")
        html := SSOK_AdminCalendar_HttpText("GET", SSOK_AdminCalendar_GetBusanUrl() . "&dateY=" . y . "&dateM=" . (m + 0), "", error)
    else
    {
        query := "boardId=BBS_0000084&menuCd=DOM_000000106002001000&searchStartDt=" . y . "-" . m . "-01&searchEndDt=" . y . "-" . m . "-31"
        html := SSOK_AdminCalendar_HttpText("GET", "https://www.jbe.go.kr/schedule/list.jbe?" . query, "", error)
        if (!SSOK_AdminCalendar_PageIsTargetMonth(html, targetYmd, "J"))
            html := SSOK_AdminCalendar_HttpText("GET", "https://www.jbe.go.kr/board/list.jbe?" . query, "", error)
    }
    if (html != "" && SSOK_AdminCalendar_PageIsTargetMonth(html, targetYmd, siteCode))
    {
        pages[key] := {html:html, tick:A_TickCount}
        error := ""
        return html
    }
    if (error = "")
        error := "선택한 월(" . y . "-" . m . ")의 달력 응답을 확인하지 못했습니다."
    return ""
}

SSOK_AdminCalendar_ResponseBodyToUtf8(body)
{
    try
    {
        stream := ComObjCreate("ADODB.Stream")
        stream.Type := 1
        stream.Open()
        stream.Write(body)
        stream.Position := 0
        stream.Type := 2
        stream.Charset := "utf-8"

        text := stream.ReadText()
        stream.Close()

        return text
    }
    catch e
    {
        return ""
    }
}

SSOK_AdminCalendar_ParseToday(html)
{
    todayYmd := A_YYYY . A_MM . A_DD
    return SSOK_AdminCalendar_ParseDate(html, todayYmd)
}

SSOK_AdminCalendar_ParseDate(html, targetYmd)
{
    if !RegExMatch(targetYmd, "^\d{8}$")
        targetYmd := A_YYYY . A_MM . A_DD
    if !SSOK_AdminCalendar_PageIsTargetMonth(html, targetYmd, "J")
        return {ok:false, text:"", count:0, error:"선택한 월의 전북교육청 달력을 확인하지 못했습니다.", events:[]}
    ; 다른 표의 숫자를 날짜로 오인하지 않도록 월별일정 표로 한정합니다.
    if !RegExMatch(html, "is)<table\b[^>]*>\s*<caption>\s*<strong>월별일정</strong>.*?</table>", calendarTable)
        return {ok:false, text:"", count:0, error:"전북교육청 달력 표를 찾지 못했습니다.", events:[]}
    html := calendarTable
    day := SubStr(targetYmd, 7, 2) + 0
    cellHtml := ""

    ; 오늘을 선택한 경우에는 서버의 '오늘날짜' 표시를 가장 먼저 사용합니다.
    todayYmd := A_YYYY . A_MM . A_DD
    if (targetYmd = todayYmd)
    {
        patToday := "is)<td\b[^>]*>(?:(?!</td>)[\s\S])*?오늘날짜(?:(?!</td>)[\s\S])*?</td>"
        if RegExMatch(html, patToday, mToday)
            cellHtml := mToday
    }

    ; 2순위: 모든 td를 순회하며 셀의 첫 숫자가 선택 날짜인지 확인
    if (cellHtml = "")
    {
        pos := 1

        while (pos := RegExMatch(html, "is)<td\b[^>]*>.*?</td>", mCell, pos))
        {
            plain := SSOK_AdminCalendar_HtmlToText(mCell)

            if RegExMatch(plain, "^\s*0?" . day . "(?:\s|오늘날짜|$)")
            {
                cellHtml := mCell
                break
            }

            pos += StrLen(mCell)
        }
    }

    if (cellHtml = "")
        return {ok:false, text:"", count:0, error:"선택 날짜의 달력 칸을 찾지 못했습니다.", events:[]}

    ; 선택 날짜 칸을 찾았으면 일정이 한 건도 없어도 정상입니다.
    events := []
    pos := 1

    while (pos := RegExMatch(cellHtml, "is)<li\b[^>]*>(.*?)</li>", mItem, pos))
    {
        item := SSOK_AdminCalendar_HtmlToText(mItem1)
        item := RegExReplace(item, "^\s*\d{1,2}\.\d{1,2}\.\s*", "")

        if (item != "")
            events.Push(item)

        pos += StrLen(mItem)
    }

    if (!events.Length())
        return {ok:true, text:"", count:0, error:"", events:events}

    out := SSOK_AdminCalendar_FormatEvents(events)
    return {ok:true, text:out, count:events.Length(), error:"", events:events}
}

SSOK_AdminCalendar_HtmlToText(fragment)
{
    s := fragment . ""

    ; 줄바꿈 태그는 텍스트 줄바꿈으로
    s := RegExReplace(s, "is)<br\s*/?>", "`n")
    s := RegExReplace(s, "is)</p\s*>", "`n")
    s := RegExReplace(s, "is)</div\s*>", "`n")

    ; 나머지 태그 제거
    s := RegExReplace(s, "is)<[^>]+>", " ")

    ; 자주 쓰는 HTML entity 복원
    s := StrReplace(s, "&nbsp;", " ")
    s := StrReplace(s, "&#160;", " ")
    s := StrReplace(s, "&amp;", "&")
    s := StrReplace(s, "&lt;", "<")
    s := StrReplace(s, "&gt;", ">")
    s := StrReplace(s, "&quot;", Chr(34))
    s := StrReplace(s, "&#39;", "'")

    return SSOK_AdminCalendar_CleanText(s)
}

SSOK_AdminCalendar_CleanText(text)
{
    s := text . ""
    s := StrReplace(s, Chr(160), " ")
    s := StrReplace(s, "`r", " ")
    s := RegExReplace(s, "[ `t]+", " ")
    s := RegExReplace(s, " *`n *", "`n")
    s := RegExReplace(s, "`n{2,}", "`n")

    return Trim(s)
}


; ============================================================================
; 국세청 · 조달청 업체정보 조회
; 국세청: 사업자등록 상태조회
; 조달청: 업체 기본정보 / 등록업종 / 현재 유효 부정당제재
; ============================================================================

SSOK_CompanyInfo_Search:
    SSOK_LocalHasNext := false
    SSOK_LocalPage := 0
    GuiControl, SSOKCompanyInfo:Disable, SSOK_LocalNextButton
    GuiControl, SSOKCompanyInfo:Disable, SSOK_LocalPrevButton
    Gui, SSOKCompanyInfo:Submit, NoHide

    bizno := RegExReplace(SSOK_CompanyBizNo, "\D", "")
    inputName := Trim(SSOK_CompanyName)

    if (bizno = "" && inputName = "")
    {
        MsgBox, 48, 업체정보 조회, 사업자등록번호 또는 업체명/기관명을 입력해 주세요.
        return
    }

    if (bizno != "" && StrLen(bizno) != 10)
    {
        MsgBox, 48, 업체정보 조회, 사업자등록번호는 숫자 10자리여야 합니다.
        return
    }

    if (bizno != "")
    {
        SSOK_CompanyBizNo := bizno
        GuiControl, SSOKCompanyInfo:, SSOK_CompanyBizNo, %bizno%
        GuiControl, SSOKCompanyInfo:, SSOK_CompanyStatus, 조회 중... 국세청·조달업체·수요기관 정보를 확인하고 있습니다.
        SSOK_CompanyInfo_SetResult("조회 중입니다...")

        result := SSOK_CompanyInfo_QueryAll(bizno, inputName)
    }
    else
    {
        ; 이름만 입력한 경우 조달업체 역검색은 공식 사용자정보 API가 지원하지 않지만
        ; 수요기관은 수요기관명(dminsttNm)으로 검색할 수 있습니다.
        GuiControl, SSOKCompanyInfo:, SSOK_CompanyStatus, 수요기관명으로 조달청 수요기관 정보를 검색하고 있습니다.
        SSOK_CompanyInfo_SetResult("조회 중입니다...")

        result := SSOK_CompanyInfo_QueryByName(inputName)
    }

    SSOK_CompanyInfo_SetResult(result)
    GuiControl, SSOKCompanyInfo:, SSOK_CompanyStatus, 조회 완료
return

SSOK_CompanyInfo_Clear:
    SSOK_LocalHasNext := false
    SSOK_LocalPage := 0
    GuiControl, SSOKCompanyInfo:Disable, SSOK_LocalNextButton
    GuiControl, SSOKCompanyInfo:Disable, SSOK_LocalPrevButton
    GuiControl, SSOKCompanyInfo:Choose, SSOK_CompanyRegion, 1
    SSOK_CompanyBizNo := ""
    SSOK_CompanyName := ""
    GuiControl, SSOKCompanyInfo:, SSOK_CompanyBizNo,
    GuiControl, SSOKCompanyInfo:, SSOK_CompanyName,
    SSOK_CompanyInfo_SetResult("")
    GuiControl, SSOKCompanyInfo:, SSOK_CompanyStatus, 사업자번호 또는 업체명/기관명을 입력하세요. 이름만 입력해도 검색합니다. (이름만 조회도 가능)
return

SSOK_CompanyInfo_OpenNTS:
    SSOK_Tool_OpenUrlPreferred("https://www.data.go.kr/data/15081808/openapi.do")
return

SSOK_CompanyInfo_OpenG2B:
    SSOK_Tool_OpenUrlPreferred("https://www.data.go.kr/data/15129466/openapi.do")
return

SSOK_CompanyInfo_OpenFSC:
    SSOK_Tool_OpenUrlPreferred("https://www.data.go.kr/data/15043184/openapi.do")
return

SSOKCompanyInfoGuiClose:
SSOKCompanyInfoGuiEscape:
    Gui, SSOKCompanyInfo:Destroy
return

SSOK_CompanyInfo_LocalSearch:
    Gui, SSOKCompanyInfo:+OwnDialogs
    Gui, SSOKCompanyInfo:Submit, NoHide
    SSOK_LocalQuery := Trim(SSOK_CompanyName)
    if (SSOK_LocalQuery = "")
    {
        MsgBox, 48, 지역 업체 검색, 업체명/기관명 칸에 업체명 또는 업종(인쇄·문구 등)을 입력하세요.
        return
    }
    if (SSOK_CompanyRegion = "전체" || SSOK_CompanyRegion = "")
    {
        MsgBox, 48, 지역 업체 검색, 먼저 검색할 시·도를 선택하세요.
        return
    }
    SSOK_LocalPage := 1
    SSOK_LocalRegion := SSOK_CompanyRegion
    SSOK_LocalDistrict := ""
    Gosub, SSOK_CompanyInfo_LocalRender
return

SSOK_CompanyInfo_LocalNext:
    if (SSOK_LocalHasNext)
    {
        SSOK_LocalPage++
        Gosub, SSOK_CompanyInfo_LocalRender
        if (!SSOK_LocalOk)
            SSOK_LocalPage--
    }
return

SSOK_CompanyInfo_LocalPrev:
    if (SSOK_LocalPage > 1)
    {
        SSOK_LocalPage--
        Gosub, SSOK_CompanyInfo_LocalRender
        if (!SSOK_LocalOk)
            SSOK_LocalPage++
    }
return

SSOK_CompanyInfo_LocalRender:
    GuiControl, SSOKCompanyInfo:, SSOK_CompanyStatus, 지역 업체를 검색하고 있습니다...
    GuiControl, SSOKCompanyInfo:Disable, SSOK_LocalNextButton
    GuiControl, SSOKCompanyInfo:Disable, SSOK_LocalPrevButton
    result := SSOK_CompanyInfo_LocalQuery(SSOK_LocalQuery, SSOK_LocalRegion, SSOK_LocalDistrict, SSOK_LocalPage, SSOK_LocalHasNext, SSOK_LocalOk)
    SSOK_CompanyInfo_SetResult(result)
    if (SSOK_LocalOk)
    {
        if (SSOK_LocalHasNext)
            GuiControl, SSOKCompanyInfo:Enable, SSOK_LocalNextButton
        if (SSOK_LocalPage > 1)
            GuiControl, SSOKCompanyInfo:Enable, SSOK_LocalPrevButton
        GuiControl, SSOKCompanyInfo:, SSOK_CompanyStatus, % "지역 업체 검색 완료 / " . SSOK_LocalPage . "페이지"
    }
    else
        GuiControl, SSOKCompanyInfo:, SSOK_CompanyStatus, 지역 업체 검색 실패: 결과 안내를 확인하세요.
return

SSOK_CompanyInfo_LocalKey:
    global SSOK_IniFile
    InputBox, localKey, 카카오 검색 설정, 카카오 REST API 키를 입력하세요.`n키는 현재 쏙 설정 파일에 저장됩니다., HIDE, 420, 165
    if ErrorLevel
        return
    localKey := Trim(localKey)
    if !RegExMatch(localKey, "i)^[a-f0-9]{32}$")
    {
        MsgBox, 48, 카카오 검색 설정, REST API 키 형식을 확인하세요. 32자리 영문·숫자 키를 입력하세요.
        return
    }
    IniWrite, %localKey%, %SSOK_IniFile%, CompanyInfo, KakaoRestKey
    if ErrorLevel
        MsgBox, 16, 카카오 검색 설정, 설정을 저장하지 못했습니다.
    else
        MsgBox, 64, 카카오 검색 설정, 저장했습니다. 지역과 업체명·업종을 입력한 뒤 지역 업체 검색을 누르세요.
return

SSOK_CompanyInfo_LocalQuery(keyword, region, district, page, ByRef hasNext, ByRef ok)
{
    global SSOK_IniFile
    hasNext := false
    ok := false
    IniRead, key, %SSOK_IniFile%, CompanyInfo, KakaoRestKey, %A_Space%
    key := Trim(key)
    if (key = "")
        key := "806a97c1786fe10f698c79524b0c5964"
    fullNames := {"충북":"충청북도", "충남":"충청남도", "전북":"전북특별자치도", "전남":"전라남도", "경북":"경상북도", "경남":"경상남도", "강원":"강원특별자치도", "경기":"경기도"}
    queryRegion := fullNames.HasKey(region) ? fullNames[region] : region
    query := Trim(queryRegion . " " . district . " " . keyword)
    url := "https://dapi.kakao.com/v2/local/search/keyword.json?query=" . SSOK_Tool_QU_UrlEncode(query) . "&size=15&page=" . page
    try
    {
        req := ComObjCreate("WinHttp.WinHttpRequest.5.1")
        req.SetTimeouts(4000, 4000, 8000, 8000)
        req.Open("GET", url, false)
        req.SetRequestHeader("Authorization", "KakaoAK " . key)
        req.Send()
        if (req.Status != 200)
        {
            errorBody := req.ResponseText . ""
            errorMessage := SSOK_CompanyInfo_LocalJsonString(errorBody, "message")
            if (errorMessage = "")
                errorMessage := SSOK_CompanyInfo_LocalJsonString(errorBody, "msg")
            errorMessage := StrReplace(errorMessage, key, "[키 생략]")
            if InStr(errorMessage, "disabled OPEN_MAP_AND_LOCAL")
                return "카카오 앱에서 지도·로컬 서비스가 비활성화되어 있습니다.`r`n카카오디벨로퍼스 → 해당 앱 → 카카오맵/로컬 설정에서 사용을 활성화한 뒤 다시 검색하세요.`r`nhttps://developers.kakao.com/console/app"
            return "지역 업체 조회 실패: HTTP " . req.Status . "`r`n" . errorMessage . "`r`n카카오 REST API 키와 로컬 API 사용 설정·호출 한도를 확인하세요."
        }
        body := req.ResponseText . ""
    }
    catch e
        return "지역 업체 검색에 연결하지 못했습니다. 인터넷 연결을 확인하세요."
    out := "■ 지역 업체 검색: " . query . " / " . page . "페이지`r`n"
    out .= "※ 지도 등록 업체 정보입니다. 사업자등록 여부는 사업자번호로 별도 확인하세요.`r`n※ 이메일은 제공되지 않습니다. 업체 홈페이지 또는 전화로 확인하세요.`r`n`r`n"
    dq := Chr(34)
    pattern := "\{(?:[^{}" . dq . "]|" . dq . "(?:\\.|[^" . dq . "\\])*" . dq . ")*\}"
    pos := 1, shown := 0
    while (pos := RegExMatch(body, pattern, item, pos))
    {
        pos += StrLen(item)
        name := SSOK_CompanyInfo_LocalJsonString(item, "place_name")
        if (name = "")
            continue
        address := SSOK_CompanyInfo_LocalJsonString(item, "address_name")
        if (SSOK_CompanyInfo_RegionOf(address) != region)
            continue
        shown++
        phone := SSOK_CompanyInfo_LocalJsonString(item, "phone")
        road := SSOK_CompanyInfo_LocalJsonString(item, "road_address_name")
        category := SSOK_CompanyInfo_LocalJsonString(item, "category_name")
        link := SSOK_CompanyInfo_LocalJsonString(item, "place_url")
        out .= "[" . shown . "] " . name . "`r`n"
        out .= "전화: " . SSOK_CompanyInfo_ValueOrDash(phone) . "`r`n주소: " . (road != "" ? road : address) . "`r`n업종: " . category . "`r`n지도: " . link . "`r`n`r`n"
    }
    if !RegExMatch(body, dq . "is_end" . dq . "\s*:\s*(true|false)", meta)
        return "지역 업체 검색 응답을 해석하지 못했습니다. 다시 조회하세요."
    hasNext := (meta1 = "false" && page < 45)
    ok := true
    if (shown = 0)
        out .= "이 페이지에 선택 지역의 업체가 없습니다. 다음 페이지 또는 다른 검색어를 확인하세요.`r`n"
    out .= "출처: 카카오맵 / 이 페이지의 선택 지역 업체 " . shown . "건`r`n"
    if (hasNext)
        out .= "[다음] 버튼으로 나머지 결과를 확인하세요."
    else
        out .= "검색 서비스에서 제공하는 마지막 페이지입니다. 결과가 많으면 시·군·구나 업종을 더 구체적으로 입력하세요."
    return out
}

SSOK_CompanyInfo_LocalJsonString(json, key)
{
    value := SSOK_CompanyInfo_JsonString(json, key)
    pos := 1
    while (pos := RegExMatch(value, "\\u([0-9a-fA-F]{4})", escaped, pos))
    {
        value := SubStr(value, 1, pos - 1) . Chr("0x" . escaped1) . SubStr(value, pos + 6)
        pos++
    }
    return value
}

SSOK_CompanyInfo_SetResult(text)
{
    global SSOK_CompanyResultHwnd
    DllCall("SendMessageW", "Ptr", SSOK_CompanyResultHwnd, "UInt", 0xC, "Ptr", 0, "WStr", text, "Ptr")
}

SSOK_CompanyInfo_LinkNotify(wParam, lParam)
{
    global SSOK_CompanyResultHwnd
    if (!SSOK_CompanyResultHwnd || NumGet(lParam + 0, 0, "Ptr") != SSOK_CompanyResultHwnd)
        return
    if (NumGet(lParam + 0, A_PtrSize * 2, "UInt") != 0x70B)
        return
    headerSize := A_PtrSize * 3
    if (NumGet(lParam + 0, headerSize, "UInt") != 0x202)
        return
    rangeOffset := headerSize + (A_PtrSize = 8 ? 24 : 12)
    first := NumGet(lParam + 0, rangeOffset, "Int")
    last := NumGet(lParam + 0, rangeOffset + 4, "Int")
    if (first < 0 || last <= first || last - first > 2048)
        return
    VarSetCapacity(buffer, (last - first + 1) * 2, 0)
    VarSetCapacity(textRange, 8 + A_PtrSize, 0)
    NumPut(first, textRange, 0, "Int")
    NumPut(last, textRange, 4, "Int")
    NumPut(&buffer, textRange, 8, "Ptr")
    DllCall("SendMessageW", "Ptr", SSOK_CompanyResultHwnd, "UInt", 0x44B, "Ptr", 0, "Ptr", &textRange, "Ptr")
    url := StrGet(&buffer, "UTF-16")
    if RegExMatch(url, "i)^https?://")
    {
        SSOK_Tool_OpenUrlPreferred(url)
        return 1
    }
}
SSOK_CompanyInfo_Show()
{
    global SSOK_CompanyBizNo, SSOK_CompanyName
    global SSOK_CompanyResult, SSOK_CompanyStatus, SSOK_CompanyRegion, SSOK_CompanyRegionSort, SSOK_CompanyResultHwnd, SSOK_LocalNextButton, SSOK_LocalPrevButton

    Gui, SSOKCompanyInfo:Destroy
    Gui, SSOKCompanyInfo:New, +AlwaysOnTop +ToolWindow, 국세청 · 조달청 업체정보 조회
    Gui, SSOKCompanyInfo:Color, F7FBFF
    Gui, SSOKCompanyInfo:Margin, 14, 12

    Gui, SSOKCompanyInfo:Font, s12 Bold, Malgun Gothic
    Gui, SSOKCompanyInfo:Add, Text, x14 y12 w726 h28, 국세청 · 조달청 업체정보 조회

    Gui, SSOKCompanyInfo:Font, s8 Norm, Malgun Gothic
    Gui, SSOKCompanyInfo:Add, Text, x14 y43 w726 h32 c555555, 사업자번호는 국세청·조달청을, 업체명/기관명은 조달청 수요기관 + 금융위원회 기업정보를 함께 조회합니다.

    Gui, SSOKCompanyInfo:Font, s9 Bold, Malgun Gothic
    Gui, SSOKCompanyInfo:Add, Text, x14 y82 w85 h25 +0x200, 사업자번호
    Gui, SSOKCompanyInfo:Font, s9 Norm, Malgun Gothic
    Gui, SSOKCompanyInfo:Add, Edit, x102 y82 w175 h25 vSSOK_CompanyBizNo, %SSOK_CompanyBizNo%

    Gui, SSOKCompanyInfo:Font, s9 Bold, Malgun Gothic
    Gui, SSOKCompanyInfo:Add, Text, x286 y82 w90 h25 +0x200, 업체명/기관명
    Gui, SSOKCompanyInfo:Font, s9 Norm, Malgun Gothic
    Gui, SSOKCompanyInfo:Add, Edit, x380 y82 w195 h25 vSSOK_CompanyName, %SSOK_CompanyName%

    Gui, SSOKCompanyInfo:Add, Button, x586 y81 w72 h27 Default gSSOK_CompanyInfo_Search, 조회
    Gui, SSOKCompanyInfo:Add, Button, x666 y81 w72 h27 gSSOK_CompanyInfo_Clear, 초기화

    Gui, SSOKCompanyInfo:Font, s8 Norm, Malgun Gothic
    Gui, SSOKCompanyInfo:Add, Text, x14 y116 w38 h24 +0x200, 지역
    Gui, SSOKCompanyInfo:Add, DropDownList, x54 y116 w140 vSSOK_CompanyRegion, 전체||서울|부산|대구|인천|광주|대전|울산|세종|경기|강원|충북|충남|전북|전남|경북|경남|제주
    SSOK_CompanyRegionSort := false
    Gui, SSOKCompanyInfo:Add, Button, x210 y116 w118 h25 gSSOK_CompanyInfo_LocalSearch, 지역 업체 검색
    Gui, SSOKCompanyInfo:Add, Button, x338 y116 w62 h25 vSSOK_LocalPrevButton gSSOK_CompanyInfo_LocalPrev Disabled, 이전
    Gui, SSOKCompanyInfo:Add, Button, x410 y116 w62 h25 vSSOK_LocalNextButton gSSOK_CompanyInfo_LocalNext Disabled, 다음
    Gui, SSOKCompanyInfo:Add, Text, x14 y145 w724 h24 c005BAC vSSOK_CompanyStatus, 업체명·업종과 지역을 입력하세요. [조회]는 공공 기업정보, [지역 업체 검색]은 지도 업체정보입니다.

    Gui, SSOKCompanyInfo:Font, s9 Norm, Malgun Gothic
    DllCall("LoadLibrary", "Str", "Msftedit.dll", "Ptr")
    Gui, SSOKCompanyInfo:Add, Custom, ClassRICHEDIT50W x14 y174 w724 h374 +0x200844 +E0x200 HwndSSOK_CompanyResultHwnd
    SendMessage, 0x45B, 1, 0,, ahk_id %SSOK_CompanyResultHwnd%
    SendMessage, 0x445, 0, 0x04000000,, ahk_id %SSOK_CompanyResultHwnd%
    OnMessage(0x4E, "SSOK_CompanyInfo_LinkNotify")

    Gui, SSOKCompanyInfo:Font, s8 Norm, Malgun Gothic

    Gui, SSOKCompanyInfo:Show, w752 h562 Center, 국세청 · 조달청 업체정보 조회
}

SSOK_CompanyInfo_QueryAll(bizno, enteredName := "")
{
    out := ""

    ; ---------------- 국세청 ----------------
    nts := SSOK_CompanyInfo_QueryNTS(bizno, ntsErr)

    out .= "■ 국세청 사업자등록 상태`r`n"
    out .= "────────────────────────────────────────────────────────────`r`n"

    if (IsObject(nts) && nts.ok)
    {
        out .= "사업자등록번호 : " . SSOK_CompanyInfo_FormatBizNo(bizno) . "`r`n"
        out .= "사업자상태     : " . SSOK_CompanyInfo_ValueOrDash(nts.b_stt) . "`r`n"
        out .= "과세유형       : " . SSOK_CompanyInfo_ValueOrDash(nts.tax_type) . "`r`n"

        if (nts.end_dt != "")
            out .= "폐업일         : " . SSOK_CompanyInfo_FormatDate(nts.end_dt) . "`r`n"
        if (nts.tax_type_change_dt != "")
            out .= "과세유형 전환일: " . SSOK_CompanyInfo_FormatDate(nts.tax_type_change_dt) . "`r`n"
        if (nts.invoice_apply_dt != "")
            out .= "세금계산서 적용일: " . SSOK_CompanyInfo_FormatDate(nts.invoice_apply_dt) . "`r`n"
        if (nts.rbf_tax_type != "")
            out .= "직전 과세유형  : " . nts.rbf_tax_type . "`r`n"
    }
    else
        out .= "조회 실패 : " . SSOK_CompanyInfo_ValueOrDash(ntsErr) . "`r`n"

    out .= "`r`n"

    ; ---------------- 조달청 기본정보 ----------------
    basicDoc := SSOK_CompanyInfo_G2BQuery("getPrcrmntCorpBasicInfo02", 3, bizno, basicErr)

    out .= "■ 조달청 나라장터 조달업체 기본정보`r`n"
    out .= "────────────────────────────────────────────────────────────`r`n"

    g2bName := ""

    if IsObject(basicDoc)
    {
        item := basicDoc.selectSingleNode("//item")

        if IsObject(item)
        {
            g2bName := SSOK_CompanyInfo_XmlText(item, "corpNm")
            basicBizno := SSOK_CompanyInfo_XmlText(item, "bizno")
            ceoNm := SSOK_CompanyInfo_XmlText(item, "ceoNm")
            rgnNm := SSOK_CompanyInfo_XmlText(item, "rgnNm")
            zip := SSOK_CompanyInfo_XmlText(item, "zip")
            adrs := SSOK_CompanyInfo_XmlText(item, "adrs")
            dtlAdrs := SSOK_CompanyInfo_XmlText(item, "dtlAdrs")
            telNo := SSOK_CompanyInfo_XmlText(item, "telNo")
            faxNo := SSOK_CompanyInfo_XmlText(item, "faxNo")
            corpBsnsDivNm := SSOK_CompanyInfo_XmlText(item, "corpBsnsDivNm")
            mnfctDivNm := SSOK_CompanyInfo_XmlText(item, "mnfctDivNm")
            hdoffceDivNm := SSOK_CompanyInfo_XmlText(item, "hdoffceDivNm")
            opbizDt := SSOK_CompanyInfo_XmlText(item, "opbizDt")
            rgstDt := SSOK_CompanyInfo_XmlText(item, "rgstDt")
            chgDt := SSOK_CompanyInfo_XmlText(item, "chgDt")

            out .= "업체명         : " . SSOK_CompanyInfo_ValueOrDash(g2bName) . "`r`n"
            out .= "사업자등록번호 : " . SSOK_CompanyInfo_FormatBizNo((basicBizno != "") ? basicBizno : bizno) . "`r`n"
            out .= "대표자         : " . SSOK_CompanyInfo_ValueOrDash(ceoNm) . "`r`n"
            out .= "지역           : " . SSOK_CompanyInfo_ValueOrDash(rgnNm) . "`r`n"
            out .= "주소           : " . SSOK_CompanyInfo_JoinAddress(zip, adrs, dtlAdrs) . "`r`n"
            out .= "전화 / 팩스    : " . SSOK_CompanyInfo_ValueOrDash(telNo) . " / " . SSOK_CompanyInfo_ValueOrDash(faxNo) . "`r`n"
            out .= "업체업무구분   : " . SSOK_CompanyInfo_ValueOrDash(corpBsnsDivNm) . "`r`n"
            out .= "제조구분       : " . SSOK_CompanyInfo_ValueOrDash(mnfctDivNm) . "`r`n"
            out .= "본사구분       : " . SSOK_CompanyInfo_ValueOrDash(hdoffceDivNm) . "`r`n"

            if (opbizDt != "")
                out .= "개업일         : " . SSOK_CompanyInfo_FormatDate(opbizDt) . "`r`n"
            if (rgstDt != "")
                out .= "나라장터 등록  : " . SSOK_CompanyInfo_FormatDateTime(rgstDt) . "`r`n"
            if (chgDt != "")
                out .= "최근 변경      : " . SSOK_CompanyInfo_FormatDateTime(chgDt) . "`r`n"

            if (enteredName != "")
            {
                nInput := RegExReplace(enteredName, "[\s\(\)㈜주식회사]+", "")
                nG2B := RegExReplace(g2bName, "[\s\(\)㈜주식회사]+", "")

                if (nG2B != "" && nInput != "" && !InStr(nG2B, nInput) && !InStr(nInput, nG2B))
                    out .= "※ 입력 업체명 [" . enteredName . "]과 조달청 등록 업체명이 다릅니다.`r`n"
                else
                    out .= "※ 입력 업체명과 조달청 등록 업체명이 일치합니다.`r`n"
            }
        }
        else
            out .= "나라장터 조달업체 기본정보가 조회되지 않았습니다.`r`n"
    }
    else
        out .= "조회 실패 : " . SSOK_CompanyInfo_ValueOrDash(basicErr) . "`r`n"

    out .= "`r`n"

    ; ---------------- 조달청 수요기관정보 ----------------
    out .= "■ 조달청 수요기관정보`r`n"
    out .= "────────────────────────────────────────────────────────────`r`n"

    if (enteredName != "")
    {
        demandDoc := SSOK_CompanyInfo_G2BDemandQuery(enteredName, demandErr)

        if IsObject(demandDoc)
        {
            nodes := demandDoc.selectNodes("//item")
            dcnt := nodes.length

            if (dcnt <= 0)
                out .= "입력한 기관명으로 조회되는 수요기관이 없습니다.`r`n"
            else
            {
                showD := (dcnt > 8) ? 8 : dcnt

                Loop, %showD%
                {
                    dnode := nodes.item(A_Index - 1)

                    dNm := SSOK_CompanyInfo_XmlFirstText(dnode, "dminsttNm|insttNm")
                    dCd := SSOK_CompanyInfo_XmlFirstText(dnode, "dminsttCd|insttCd")
                    dDiv := SSOK_CompanyInfo_XmlFirstText(dnode, "dminsttDivNm|dminsttClsfcNm|insttDivNm|jurisdctnDivNm")
                    dRgn := SSOK_CompanyInfo_XmlFirstText(dnode, "rgnNm|areaNm")
                    dZip := SSOK_CompanyInfo_XmlFirstText(dnode, "zip|zipNo")
                    dAdrs := SSOK_CompanyInfo_XmlFirstText(dnode, "adrs|addr")
                    dDtl := SSOK_CompanyInfo_XmlFirstText(dnode, "dtlAdrs|dtlAddr")
                    dTopCd := SSOK_CompanyInfo_XmlFirstText(dnode, "topInsttCd|topDminsttCd")
                    dTopNm := SSOK_CompanyInfo_XmlFirstText(dnode, "topInsttNm|topDminsttNm")
                    dTel := SSOK_CompanyInfo_XmlFirstText(dnode, "telNo|tel")
                    dFax := SSOK_CompanyInfo_XmlFirstText(dnode, "faxNo|fax")

                    out .= "[" . A_Index . "] 기관명 : " . SSOK_CompanyInfo_ValueOrDash(dNm) . "`r`n"

                    if (dCd != "")
                        out .= "    수요기관코드 : " . dCd . "`r`n"
                    if (dDiv != "")
                        out .= "    소관/구분    : " . dDiv . "`r`n"
                    if (dRgn != "")
                        out .= "    지역         : " . dRgn . "`r`n"

                    dFullAddr := SSOK_CompanyInfo_JoinAddress(dZip, dAdrs, dDtl)
                    if (dFullAddr != "-")
                        out .= "    주소         : " . dFullAddr . "`r`n"

                    if (dTopNm != "" || dTopCd != "")
                        out .= "    최상위기관   : " . SSOK_CompanyInfo_ValueOrDash(dTopNm)
                            . (dTopCd != "" ? " [" . dTopCd . "]" : "") . "`r`n"

                    if (dTel != "" || dFax != "")
                        out .= "    전화 / 팩스  : " . SSOK_CompanyInfo_ValueOrDash(dTel)
                            . " / " . SSOK_CompanyInfo_ValueOrDash(dFax) . "`r`n"

                    if (A_Index < showD)
                        out .= "`r`n"
                }

                if (dcnt > showD)
                    out .= "`r`n외 " . (dcnt - showD) . "건`r`n"
            }
        }
        else
            out .= "조회 실패 : " . SSOK_CompanyInfo_ValueOrDash(demandErr) . "`r`n"
    }
    else
    {
        out .= "기관명을 함께 입력하면 나라장터 수요기관정보를 검색합니다.`r`n"
        out .= "※ 수요기관정보 API는 기관명 기준 검색을 지원합니다.`r`n"
    }

    out .= "`r`n"

    ; ---------------- 금융위원회 기업기본정보 ----------------
    out .= "■ 금융위원회 기업기본정보`r`n"
    out .= "────────────────────────────────────────────────────────────`r`n"

    if (enteredName != "")
        out .= SSOK_CompanyInfo_FSCResultText(enteredName, bizno)
    else
        out .= "업체명을 함께 입력하면 금융위원회 기업정보를 추가 조회합니다.`r`n"

    out .= "`r`n"

    ; ---------------- 조달청 등록업종 ----------------
    industryDoc := SSOK_CompanyInfo_G2BQuery("getPrcrmntCorpIndstrytyInfo02", 1, bizno, industryErr)

    out .= "■ 조달청 등록업종`r`n"
    out .= "────────────────────────────────────────────────────────────`r`n"

    if IsObject(industryDoc)
    {
        nodes := industryDoc.selectNodes("//item")
        cnt := nodes.length

        if (cnt <= 0)
            out .= "등록업종 정보가 조회되지 않았습니다.`r`n"
        else
        {
            showCnt := cnt

            Loop, %showCnt%
            {
                node := nodes.item(A_Index - 1)
                cd := SSOK_CompanyInfo_XmlText(node, "indstrytyCd")
                nm := SSOK_CompanyInfo_XmlText(node, "indstrytyNm")
                stats := SSOK_CompanyInfo_XmlText(node, "indstrytyStatsNm")
                expiry := SSOK_CompanyInfo_XmlText(node, "vldPrdExprtDt")
                rep := SSOK_CompanyInfo_XmlText(node, "rprsntIndstrytyYn")

                line := A_Index . ". [" . SSOK_CompanyInfo_ValueOrDash(cd) . "] " . SSOK_CompanyInfo_ValueOrDash(nm)

                if (stats != "")
                    line .= " / " . stats
                if (expiry != "")
                    line .= " / 유효기간 " . SSOK_CompanyInfo_FormatDate(expiry)
                if (rep = "Y")
                    line .= " / 대표업종"

                out .= line . "`r`n"
            }

            if (cnt > showCnt)
                out .= "외 " . (cnt - showCnt) . "건`r`n"
        }
    }
    else
        out .= "조회 실패 : " . SSOK_CompanyInfo_ValueOrDash(industryErr) . "`r`n"

    out .= "`r`n"

    ; ---------------- 조달청 부정당 제재 ----------------
    sanctionDoc := SSOK_CompanyInfo_G2BQuery("getUnptRsttCorpInfo02", 1, bizno, sanctionErr)

    out .= "■ 조달청 부정당 제재업체 정보`r`n"
    out .= "────────────────────────────────────────────────────────────`r`n"

    if IsObject(sanctionDoc)
    {
        nodes := sanctionDoc.selectNodes("//item")
        cnt := nodes.length

        if (cnt <= 0)
        {
            out .= "현재 유효한 부정당 제재 : 없음`r`n"
            out .= "※ 현재 조회되는 유효 제재가 없다는 뜻이며, 과거 만료·해제 제재의 존재 여부까지 의미하지는 않습니다.`r`n"
        }
        else
        {
            out .= "현재 유효한 부정당 제재 : 있음 (" . cnt . "건)`r`n"

            showCnt := (cnt > 10) ? 10 : cnt

            Loop, %showCnt%
            {
                node := nodes.item(A_Index - 1)

                sCorp := SSOK_CompanyInfo_XmlText(node, "corpNm")
                sBegin := SSOK_CompanyInfo_XmlText(node, "rsttBgnDate")
                sEnd := SSOK_CompanyInfo_XmlText(node, "rsttEndDate")
                sInst := SSOK_CompanyInfo_XmlText(node, "insttNm")
                sLaw := SSOK_CompanyInfo_XmlText(node, "lawordNm")
                sClause := SSOK_CompanyInfo_XmlText(node, "lawordArtclClause")
                sProgress := SSOK_CompanyInfo_XmlText(node, "rsttProgrsNm")

                out .= "`r`n[" . A_Index . "] " . SSOK_CompanyInfo_ValueOrDash(sCorp) . "`r`n"
                out .= "제재기간 : " . SSOK_CompanyInfo_FormatDate(sBegin) . " ~ " . SSOK_CompanyInfo_FormatDate(sEnd) . "`r`n"
                out .= "제재기관 : " . SSOK_CompanyInfo_ValueOrDash(sInst) . "`r`n"
                out .= "근거법령 : " . SSOK_CompanyInfo_ValueOrDash(sLaw)

                if (sClause != "")
                    out .= " " . sClause

                out .= "`r`n"
                out .= "제재상태 : " . SSOK_CompanyInfo_ValueOrDash(sProgress) . "`r`n"
            }
        }
    }
    else
        out .= "조회 실패 : " . SSOK_CompanyInfo_ValueOrDash(sanctionErr) . "`r`n"

    out .= "`r`n"
    out .= "────────────────────────────────────────────────────────────`r`n"
    out .= "출처: 국세청 사업자등록정보 상태조회 / 조달청 나라장터 사용자정보서비스`r`n"
    out .= "조회 사업자번호: " . SSOK_CompanyInfo_FormatBizNo(bizno)

    return out
}

SSOK_CompanyInfo_QueryByName(name)
{
    out := ""

    ; ==========================================================
    ; 1. 조달청 수요기관명 검색
    ; ==========================================================
    out .= "■ 조달청 수요기관명 검색`r`n"
    out .= "────────────────────────────────────────────────────────────`r`n"
    out .= "검색어 : " . name . "`r`n`r`n"

    demandDoc := SSOK_CompanyInfo_G2BDemandQuery(name, demandErr)

    if IsObject(demandDoc)
    {
        nodes := SSOK_CompanyInfo_RegionalNodes(demandDoc, false)
        cnt := nodes.Length()

        if (cnt <= 0)
            out .= "일치하는 수요기관을 찾지 못했습니다.`r`n"
        else
        {
            showCnt := cnt

            Loop, %showCnt%
            {
                node := nodes[A_Index]

                nm := SSOK_CompanyInfo_XmlFirstText(node, "dminsttNm|insttNm")
                cd := SSOK_CompanyInfo_XmlFirstText(node, "dminsttCd|insttCd")
                divNm := SSOK_CompanyInfo_XmlFirstText(node, "dminsttDivNm|dminsttClsfcNm|insttDivNm|jurisdctnDivNm")
                rgn := SSOK_CompanyInfo_XmlFirstText(node, "rgnNm|areaNm")
                zip := SSOK_CompanyInfo_XmlFirstText(node, "zip|zipNo")
                adrs := SSOK_CompanyInfo_XmlFirstText(node, "adrs|addr")
                dtl := SSOK_CompanyInfo_XmlFirstText(node, "dtlAdrs|dtlAddr")
                topCd := SSOK_CompanyInfo_XmlFirstText(node, "topInsttCd|topDminsttCd")
                topNm := SSOK_CompanyInfo_XmlFirstText(node, "topInsttNm|topDminsttNm")

                out .= "[" . A_Index . "] " . SSOK_CompanyInfo_ValueOrDash(nm) . "`r`n"

                if (cd != "")
                    out .= "    수요기관코드 : " . cd . "`r`n"
                if (divNm != "")
                    out .= "    소관/구분    : " . divNm . "`r`n"
                if (rgn != "")
                    out .= "    지역         : " . rgn . "`r`n"

                fullAddr := SSOK_CompanyInfo_JoinAddress(zip, adrs, dtl)
                if (fullAddr != "-")
                    out .= "    주소         : " . fullAddr . "`r`n"

                if (topNm != "" || topCd != "")
                    out .= "    최상위기관   : " . SSOK_CompanyInfo_ValueOrDash(topNm)
                        . (topCd != "" ? " [" . topCd . "]" : "") . "`r`n"

                if (A_Index < showCnt)
                    out .= "`r`n"
            }

            if (cnt > showCnt)
                out .= "`r`n외 " . (cnt - showCnt) . "건`r`n"
        }
    }
    else
        out .= "조회 실패 : " . SSOK_CompanyInfo_ValueOrDash(demandErr) . "`r`n"

    ; ==========================================================
    ; 2. 금융위원회 기업기본정보
    ; ==========================================================
    out .= "`r`n"
    out .= "■ 금융위원회 기업기본정보`r`n"
    out .= "────────────────────────────────────────────────────────────`r`n"
    out .= SSOK_CompanyInfo_FSCResultText(name)

    out .= "`r`n────────────────────────────────────────────────────────────`r`n"
    out .= "※ 기관명은 조달청 수요기관에서, 일반 법인명은 금융위원회 기업기본정보에서 찾습니다.`r`n"
    out .= "※ 금융위원회 기업정보는 실시간 자료가 아니라 일 단위로 갱신됩니다."

    return out
}

SSOK_CompanyInfo_G2BDemandQuery(name, ByRef errMsg)
{
    errMsg := ""

    ; getDminsttInfo02는 조회구분(inqryDiv)이 필수입니다.
    ; 기관명 검색용 조회구분을 우선 호출하고,
    ; API 측 조회구분 정의가 달라진 경우 필수값 오류(08/10)에 한해서만
    ; 후보 조회구분을 순차 확인하여 실제 기관명이 검색되는 정상응답만 사용합니다.
    modes := ["2", "1", "3", "4"]

    firstNormalDoc := ""
    lastErr := ""

    for _, mode in modes
    {
        doc := SSOK_CompanyInfo_G2BDemandRequest(name, mode, resultCode, resultMsg)

        if !IsObject(doc)
        {
            if (resultMsg != "")
                lastErr := resultMsg
            continue
        }

        ; 필수값/조회조건 오류이면 다음 조회구분을 확인
        if (resultCode = "08" || resultCode = "10" || resultCode = "11" || resultCode = "12")
        {
            lastErr := "조달청 수요기관 API 오류 [" . resultCode . "] " . resultMsg
            continue
        }

        ; 데이터 없음은 정상적인 빈 결과
        if (resultCode = "03" || resultCode = "07")
        {
            if !IsObject(firstNormalDoc)
                firstNormalDoc := doc
            continue
        }

        if (resultCode != "" && resultCode != "00" && resultCode != "0")
        {
            lastErr := "조달청 수요기관 API 오류 [" . resultCode . "] " . resultMsg
            continue
        }

        if !IsObject(firstNormalDoc)
            firstNormalDoc := doc

        ; 실제 반환 기관명 중 검색어와 대응하는 항목이 있으면 이 조회구분이 맞음
        if SSOK_CompanyInfo_DemandHasNameMatch(doc, name)
            return doc

        ; 정상 0건이면 다른 조회구분까지 확인해 본다.
        nodes := doc.selectNodes("//item")
        if (nodes.length <= 0)
            continue
    }

    if IsObject(firstNormalDoc)
        return firstNormalDoc

    if (lastErr = "")
        lastErr := "조달청 수요기관 정보를 조회하지 못했습니다."

    errMsg := lastErr
    return ""

}

SSOK_CompanyInfo_G2BDemandRequest(name, inqryDiv, ByRef resultCode, ByRef resultMsg)
{
    resultCode := ""
    resultMsg := ""

    key := SSOK_CompanyInfo_GetServiceKey()

    url := "https://apis.data.go.kr/1230000/ao/UsrInfoService02/getDminsttInfo02"
        . "?serviceKey=" . SSOK_Tool_QU_UrlEncode(key)
        . "&numOfRows=100"
        . "&pageNo=1"
        . "&type=xml"
        . "&inqryDiv=" . inqryDiv
        . "&dminsttNm=" . SSOK_Tool_QU_UrlEncode(name)

    try
    {
        req := ComObjCreate("WinHttp.WinHttpRequest.5.1")
        req.SetTimeouts(4000, 4000, 8000, 8000)
        req.Open("GET", url, false)
        req.SetRequestHeader("Accept", "application/xml,text/xml,*/*")
        req.Send()

        httpStatus := req.Status
        body := req.ResponseText . ""
    }
    catch e
    {
        resultMsg := "조달청 수요기관 API 호출 실패: " . e.Message
        return ""
    }

    if (httpStatus < 200 || httpStatus >= 300)
    {
        resultMsg := "조달청 수요기관 API 응답 오류: HTTP " . httpStatus
        return ""
    }

    try
    {
        doc := ComObjCreate("MSXML2.DOMDocument.6.0")
        doc.async := false
        doc.validateOnParse := false

        if !doc.loadXML(body)
        {
            resultMsg := "조달청 수요기관 API XML 응답을 해석하지 못했습니다."
            return ""
        }

        codeNode := doc.selectSingleNode("//resultCode")
        msgNode := doc.selectSingleNode("//resultMsg")

        resultCode := IsObject(codeNode) ? Trim(codeNode.text . "") : ""
        resultMsg := IsObject(msgNode) ? Trim(msgNode.text . "") : ""

        return doc
    }
    catch e
    {
        resultMsg := "조달청 수요기관 API 응답 처리 실패: " . e.Message
        return ""
    }
}

SSOK_CompanyInfo_DemandHasNameMatch(doc, searchName)
{
    if !IsObject(doc)
        return false

    needle := SSOK_CompanyInfo_NormalizeName(searchName)

    if (needle = "")
        return false

    nodes := doc.selectNodes("//item")

    Loop, % nodes.length
    {
        node := nodes.item(A_Index - 1)
        nm := SSOK_CompanyInfo_XmlFirstText(node, "dminsttNm|insttNm")
        hay := SSOK_CompanyInfo_NormalizeName(nm)

        if (hay != "" && (InStr(hay, needle) || InStr(needle, hay)))
            return true
    }

    return false
}

SSOK_CompanyInfo_XmlFirstText(parentNode, tagNames)
{
    if !IsObject(parentNode)
        return ""

    Loop, Parse, tagNames, |
    {
        tag := A_LoopField
        try
            node := parentNode.selectSingleNode("./" . tag)
        catch
            node := ""

        if IsObject(node)
        {
            value := Trim(node.text . "")
            if (value != "")
                return value
        }
    }

    return ""
}

SSOK_CompanyInfo_FSCResultText(name, compareBizNo := "")
{
    doc := SSOK_CompanyInfo_FSCQueryByName(name, errMsg)

    if !IsObject(doc)
        return "조회 실패 : " . SSOK_CompanyInfo_ValueOrDash(errMsg) . "`r`n"

    nodes := SSOK_CompanyInfo_RegionalNodes(doc, true)
    cnt := nodes.Length()

    if (cnt <= 0)
        return "일치하는 기업정보를 찾지 못했습니다.`r`n"

    out := ""
    seen := {}
    shown := 0
    compareBizNo := RegExReplace(compareBizNo . "", "\D", "")

    Loop, % cnt
    {
        node := nodes[A_Index]

        corpNm := SSOK_CompanyInfo_XmlFirstText(node, "corpNm")
        crno := SSOK_CompanyInfo_XmlFirstText(node, "crno")
        bzno := SSOK_CompanyInfo_XmlFirstText(node, "bzno")

        dedupKey := corpNm . "|" . crno . "|" . bzno

        if seen.HasKey(dedupKey)
            continue

        seen[dedupKey] := true
        shown++


        rpr := SSOK_CompanyInfo_XmlFirstText(node, "enpRprFnm")
        corpType := SSOK_CompanyInfo_XmlFirstText(node, "corpDcdNm")
        market := SSOK_CompanyInfo_XmlFirstText(node, "corpRegMrktDcdNm")
        estbDt := SSOK_CompanyInfo_XmlFirstText(node, "enpEstbDt")
        sicNm := SSOK_CompanyInfo_XmlFirstText(node, "sicNm")
        mainBiz := SSOK_CompanyInfo_XmlFirstText(node, "enpMainBizNm")
        zip := SSOK_CompanyInfo_XmlFirstText(node, "enpOzpno")
        addr := SSOK_CompanyInfo_XmlFirstText(node, "enpBsadr")
        dtlAddr := SSOK_CompanyInfo_XmlFirstText(node, "enpDtadr")
        tel := SSOK_CompanyInfo_XmlFirstText(node, "enpTlno")
        homepage := SSOK_CompanyInfo_XmlFirstText(node, "enpHmpgUrl")
        empCnt := SSOK_CompanyInfo_XmlFirstText(node, "enpEmpeCnt")

        out .= "[" . shown . "] " . SSOK_CompanyInfo_ValueOrDash(corpNm) . "`r`n"

        if (bzno != "")
        {
            out .= "    사업자번호   : " . SSOK_CompanyInfo_FormatBizNo(bzno)

            if (compareBizNo != "")
            {
                if (RegExReplace(bzno, "\D", "") = compareBizNo)
                    out .= "  [입력 사업자번호와 일치]"
                else
                    out .= "  [입력 사업자번호와 다름]"
            }

            out .= "`r`n"
        }

        if (crno != "")
            out .= "    법인등록번호 : " . crno . "`r`n"
        if (rpr != "")
            out .= "    대표자       : " . rpr . "`r`n"
        if (corpType != "")
            out .= "    법인구분     : " . corpType . "`r`n"
        if (market != "")
            out .= "    시장구분     : " . market . "`r`n"
        if (estbDt != "")
            out .= "    설립일       : " . SSOK_CompanyInfo_FormatDate(estbDt) . "`r`n"
        if (sicNm != "")
            out .= "    업종         : " . sicNm . "`r`n"
        if (mainBiz != "")
            out .= "    주요사업     : " . mainBiz . "`r`n"

        fullAddr := SSOK_CompanyInfo_JoinAddress(zip, addr, dtlAddr)
        if (fullAddr != "-")
            out .= "    주소         : " . fullAddr . "`r`n"

        if (tel != "")
            out .= "    전화         : " . tel . "`r`n"
        if (homepage != "")
            out .= "    홈페이지     : " . homepage . "`r`n"
        if (empCnt != "" && empCnt != "0")
            out .= "    종업원수     : " . empCnt . "`r`n"

        out .= "`r`n"
    }

    if (shown = 0)
        return "일치하는 기업정보를 찾지 못했습니다.`r`n"

    out .= "표시 기업: " . shown . "건 / 조회된 첫 페이지 " . cnt . "건에서 중복 및 지역 조건을 적용했습니다.`r`n"

    return out
}

SSOK_CompanyInfo_FSCQueryByName(name, ByRef errMsg)
{
    errMsg := ""
    key := SSOK_CompanyInfo_GetServiceKey()

    base := "https://apis.data.go.kr/1160100/service/GetCorpBasicInfoService_V2/getCorpOutline_V2"

    url := base
        . "?ServiceKey=" . SSOK_Tool_QU_UrlEncode(key)
        . "&pageNo=1"
        . "&numOfRows=100"
        . "&resultType=xml"
        . "&corpNm=" . SSOK_Tool_QU_UrlEncode(name)

    doc := SSOK_CompanyInfo_FSCRequestXml(url, firstErr)

    if IsObject(doc)
        return doc

    ; 일부 환경에서 resultType 값 처리 방식이 다른 경우 기본 XML로 한 번 더 시도
    url2 := base
        . "?ServiceKey=" . SSOK_Tool_QU_UrlEncode(key)
        . "&pageNo=1"
        . "&numOfRows=100"
        . "&corpNm=" . SSOK_Tool_QU_UrlEncode(name)

    doc := SSOK_CompanyInfo_FSCRequestXml(url2, secondErr)

    if IsObject(doc)
        return doc

    errMsg := (secondErr != "") ? secondErr : firstErr
    return ""
}

SSOK_CompanyInfo_FSCRequestXml(url, ByRef errMsg)
{
    errMsg := ""

    try
    {
        req := ComObjCreate("WinHttp.WinHttpRequest.5.1")
        req.SetTimeouts(4000, 4000, 8000, 8000)
        req.Open("GET", url, false)
        req.SetRequestHeader("Accept", "application/xml,text/xml,*/*")
        req.Send()

        httpStatus := req.Status
        body := req.ResponseText . ""
    }
    catch e
    {
        errMsg := "금융위원회 기업정보 API 호출 실패: " . e.Message
        return ""
    }

    if (httpStatus < 200 || httpStatus >= 300)
    {
        errMsg := "금융위원회 기업정보 API 응답 오류: HTTP " . httpStatus
        return ""
    }

    try
    {
        doc := ComObjCreate("MSXML2.DOMDocument.6.0")
        doc.async := false
        doc.validateOnParse := false

        if !doc.loadXML(body)
        {
            errMsg := "금융위원회 기업정보 XML 응답을 해석하지 못했습니다."
            return ""
        }

        codeNode := doc.selectSingleNode("//resultCode")
        msgNode := doc.selectSingleNode("//resultMsg")

        resultCode := IsObject(codeNode) ? Trim(codeNode.text . "") : ""
        resultMsg := IsObject(msgNode) ? Trim(msgNode.text . "") : ""

        if (resultCode != "" && resultCode != "00" && resultCode != "0")
        {
            errMsg := "금융위원회 기업정보 API 오류 [" . resultCode . "] " . resultMsg

            if (resultCode = "20" || resultCode = "30" || resultCode = "31")
                errMsg .= " / 공공데이터포털에서 금융위원회_기업기본정보 활용신청 상태를 확인해 주세요."

            return ""
        }

        return doc
    }
    catch e
    {
        errMsg := "금융위원회 기업정보 응답 처리 실패: " . e.Message
        return ""
    }
}

SSOK_CompanyInfo_RegionOf(address)
{
    aliases := {"서울":"서울", "부산":"부산", "대구":"대구", "인천":"인천", "광주":"광주", "대전":"대전", "울산":"울산", "세종":"세종", "경기":"경기", "강원":"강원", "충청북":"충북", "충북":"충북", "충청남":"충남", "충남":"충남", "전라북":"전북", "전북":"전북", "전라남":"전남", "전남":"전남", "경상북":"경북", "경북":"경북", "경상남":"경남", "경남":"경남", "제주":"제주"}
    address := Trim(address)
    for prefix, region in aliases
        if (InStr(address, prefix) = 1)
            return region
    return "지역 미상"
}

SSOK_CompanyInfo_RegionalNodes(doc, isCompany)
{
    global SSOK_CompanyRegion, SSOK_CompanyRegionSort
    rows := []
    nodes := doc.selectNodes("//item")
    Loop, % nodes.length
    {
        node := nodes.item(A_Index - 1)
        address := SSOK_CompanyInfo_XmlFirstText(node, isCompany ? "enpBsadr" : "adrs|addr")
        if (address = "" && !isCompany)
            address := SSOK_CompanyInfo_XmlFirstText(node, "rgnNm|areaNm")
        region := SSOK_CompanyInfo_RegionOf(address)
        if (SSOK_CompanyRegion != "" && SSOK_CompanyRegion != "전체" && region != SSOK_CompanyRegion)
            continue
        name := SSOK_CompanyInfo_XmlFirstText(node, isCompany ? "corpNm" : "dminsttNm|insttNm")
        entry := {node:node, key:region . "|" . name}
        pos := rows.Length() + 1
        if (SSOK_CompanyRegionSort)
        {
            for i, existing in rows
            {
                if (entry.key < existing.key)
                {
                    pos := i
                    break
                }
            }
        }
        rows.InsertAt(pos, entry)
    }
    result := []
    for _, entry in rows
        result.Push(entry.node)
    return result
}
SSOK_CompanyInfo_NormalizeName(value)
{
    s := Trim(value . "")
    s := RegExReplace(s, "\s+", "")
    s := StrReplace(s, "(주)", "")
    s := StrReplace(s, "㈜", "")
    s := StrReplace(s, "주식회사", "")
    s := StrReplace(s, "（주）", "")
    return s
}


SSOK_CompanyInfo_GetServiceKey()
{
    return "230ae6fe40480dce9f264334da7b436e300be9d6ce2ba45772563b6eb5a42854"
}

SSOK_CompanyInfo_QueryNTS(bizno, ByRef errMsg)
{
    errMsg := ""
    key := SSOK_CompanyInfo_GetServiceKey()
    url := "https://api.odcloud.kr/api/nts-businessman/v1/status?serviceKey=" . SSOK_Tool_QU_UrlEncode(key)

    dq := Chr(34)
    payload := "{" . dq . "b_no" . dq . ":[" . dq . bizno . dq . "]}"

    try
    {
        req := ComObjCreate("WinHttp.WinHttpRequest.5.1")
        req.SetTimeouts(4000, 4000, 8000, 8000)
        req.Open("POST", url, false)
        req.SetRequestHeader("Content-Type", "application/json")
        req.SetRequestHeader("Accept", "application/json")
        req.Send(payload)

        httpStatus := req.Status
        body := req.ResponseText . ""
    }
    catch e
    {
        errMsg := "국세청 API 호출 실패: " . e.Message
        return {ok:false}
    }

    if (httpStatus < 200 || httpStatus >= 300)
    {
        errMsg := "국세청 API 응답 오류: HTTP " . httpStatus
        return {ok:false}
    }

    statusCode := SSOK_CompanyInfo_JsonString(body, "status_code")

    if (statusCode != "" && statusCode != "OK")
    {
        errMsg := "국세청 API 상태: " . statusCode
        return {ok:false}
    }

    bNo := SSOK_CompanyInfo_JsonString(body, "b_no")
    bStt := SSOK_CompanyInfo_JsonString(body, "b_stt")
    taxType := SSOK_CompanyInfo_JsonString(body, "tax_type")
    endDt := SSOK_CompanyInfo_JsonString(body, "end_dt")
    taxChangeDt := SSOK_CompanyInfo_JsonString(body, "tax_type_change_dt")
    invoiceDt := SSOK_CompanyInfo_JsonString(body, "invoice_apply_dt")
    rbfTaxType := SSOK_CompanyInfo_JsonString(body, "rbf_tax_type")

    if (bNo = "" && bStt = "" && taxType = "")
    {
        errMsg := "사업자 상태정보를 확인할 수 없습니다."
        return {ok:false}
    }

    return {ok:true
        , b_no:bNo
        , b_stt:bStt
        , tax_type:taxType
        , end_dt:endDt
        , tax_type_change_dt:taxChangeDt
        , invoice_apply_dt:invoiceDt
        , rbf_tax_type:rbfTaxType}
}

SSOK_CompanyInfo_G2BQuery(operation, inqryDiv, bizno, ByRef errMsg)
{
    errMsg := ""
    key := SSOK_CompanyInfo_GetServiceKey()

    url := "https://apis.data.go.kr/1230000/ao/UsrInfoService02/" . operation
        . "?serviceKey=" . SSOK_Tool_QU_UrlEncode(key)
        . "&numOfRows=100&pageNo=1"
        . "&inqryDiv=" . inqryDiv
        . "&bizno=" . bizno

    try
    {
        req := ComObjCreate("WinHttp.WinHttpRequest.5.1")
        req.SetTimeouts(4000, 4000, 8000, 8000)
        req.Open("GET", url, false)
        req.SetRequestHeader("Accept", "application/xml,text/xml,*/*")
        req.Send()

        httpStatus := req.Status
        body := req.ResponseText . ""
    }
    catch e
    {
        errMsg := "조달청 API 호출 실패: " . e.Message
        return ""
    }

    if (httpStatus < 200 || httpStatus >= 300)
    {
        errMsg := "조달청 API 응답 오류: HTTP " . httpStatus
        return ""
    }

    try
    {
        doc := ComObjCreate("MSXML2.DOMDocument.6.0")
        doc.async := false
        doc.validateOnParse := false

        if !doc.loadXML(body)
        {
            errMsg := "조달청 API XML 응답을 해석하지 못했습니다."
            return ""
        }

        codeNode := doc.selectSingleNode("//resultCode")
        msgNode := doc.selectSingleNode("//resultMsg")

        resultCode := IsObject(codeNode) ? Trim(codeNode.text . "") : ""
        resultMsg := IsObject(msgNode) ? Trim(msgNode.text . "") : ""

        if (resultCode != "" && resultCode != "00" && resultCode != "0")
        {
            errMsg := "조달청 API 오류 [" . resultCode . "] " . resultMsg

            if (resultCode = "20" || resultCode = "30")
                errMsg .= " / 공공데이터포털에서 조달청 API 활용신청 승인 상태를 확인해 주세요."

            return ""
        }

        return doc
    }
    catch e
    {
        errMsg := "조달청 API 응답 처리 실패: " . e.Message
        return ""
    }
}

SSOK_CompanyInfo_XmlText(parentNode, tagName)
{
    if !IsObject(parentNode)
        return ""

    try
        node := parentNode.selectSingleNode("./" . tagName)
    catch
        return ""

    if !IsObject(node)
        return ""

    return Trim(node.text . "")
}

SSOK_CompanyInfo_JsonString(json, key)
{
    dq := Chr(34)
    pattern := dq . key . dq . "\s*:\s*" . dq . "((?:\\.|[^" . dq . "])*)" . dq

    if !RegExMatch(json, pattern, m)
        return ""

    v := m1
    v := StrReplace(v, "\" . dq, dq)
    v := StrReplace(v, "\/", "/")
    v := StrReplace(v, "\r", "`r")
    v := StrReplace(v, "\n", "`n")
    v := StrReplace(v, "\t", "`t")
    v := StrReplace(v, "\\", "\")

    return v
}

SSOK_CompanyInfo_FormatBizNo(value)
{
    s := RegExReplace(value . "", "\D", "")

    if (StrLen(s) = 10)
        return SubStr(s, 1, 3) . "-" . SubStr(s, 4, 2) . "-" . SubStr(s, 6, 5)

    return value
}

SSOK_CompanyInfo_FormatDate(value)
{
    s := RegExReplace(value . "", "\D", "")

    if (StrLen(s) >= 8)
        return SubStr(s, 1, 4) . "." . SubStr(s, 5, 2) . "." . SubStr(s, 7, 2)

    return (value != "") ? value : "-"
}

SSOK_CompanyInfo_FormatDateTime(value)
{
    s := RegExReplace(value . "", "\D", "")

    if (StrLen(s) >= 14)
        return SubStr(s, 1, 4) . "." . SubStr(s, 5, 2) . "." . SubStr(s, 7, 2)
            . " " . SubStr(s, 9, 2) . ":" . SubStr(s, 11, 2) . ":" . SubStr(s, 13, 2)

    return SSOK_CompanyInfo_FormatDate(value)
}

SSOK_CompanyInfo_ValueOrDash(value)
{
    s := Trim(value . "")
    return (s = "") ? "-" : s
}

SSOK_CompanyInfo_JoinAddress(zip, adrs, dtlAdrs)
{
    out := ""

    if (zip != "")
        out := "[" . zip . "] "

    out .= Trim(adrs . " " . dtlAdrs)
    out := Trim(out)

    return (out = "") ? "-" : out
}

SSOK_AdminCalendar_GetBusanUrl()
{
    return "https://bsss.pen.go.kr/view.do?no=58"
}

SSOK_AdminCalendar_ParseDateBusan(html, targetYmd)
{
    if !SSOK_AdminCalendar_PageIsTargetMonth(html, targetYmd, "B")
        return {ok:false, text:"", count:0, error:"선택한 월의 부산교육청 달력을 찾지 못했습니다.", events:[]}
    if !RegExMatch(html, "is)<div\b[^>]*id=[""']excel[""'][^>]*>.*?<table\b[^>]*>(.*?)</table>", table)
        return {ok:false, text:"", count:0, error:"부산교육청 일정 표를 찾지 못했습니다.", events:[]}
    events := [], seen := {}, pos := 1
    date := SubStr(targetYmd, 1, 4) . "-" . SubStr(targetYmd, 5, 2) . "-" . SubStr(targetYmd, 7, 2)
    while (pos := RegExMatch(table1, "is)<tr\b[^>]*>(.*?)</tr>", row, pos))
    {
        pos += StrLen(row)
        cells := [], cellPos := 1
        while (cellPos := RegExMatch(row1, "is)<td\b[^>]*>(.*?)</td>", cell, cellPos))
        {
            cellPos += StrLen(cell)
            cells.Push(SSOK_AdminCalendar_CleanText(SSOK_AdminCalendar_HtmlToText(cell1)))
        }
        if (cells.Length() < 5 || !RegExMatch(cells[2], "^20\d{2}-\d{2}-\d{2}$") || !RegExMatch(cells[3], "^20\d{2}-\d{2}-\d{2}$"))
            continue
        if (date < cells[2] || date > cells[3])
            continue
        item := cells[5]
        if (item != "" && !seen.HasKey(item))
        {
            seen[item] := true
            events.Push(item)
        }
    }
    return {ok:true, text:SSOK_AdminCalendar_FormatEvents(events), count:events.Length(), error:"", events:events}
}


SSOK_AdminCalendar_ShowTimetable:
    global SSOK_AdminCalSelectedDate, SSOK_OrgName, SSOK_TimetableHtml
    global SSOK_TTAllClasses, SSOK_TTGrid, SSOK_TTMaxPerio, SSOK_TTTitle
    ttDate := RegExMatch(SSOK_AdminCalSelectedDate, "^\d{8}$") ? SSOK_AdminCalSelectedDate : A_YYYY . A_MM . A_DD
    ttDateFmt := SubStr(ttDate,1,4) . "-" . SubStr(ttDate,5,2) . "-" . SubStr(ttDate,7,2)
    ttWdays := ["일", "월", "화", "수", "목", "금", "토"]
    FormatTime, ttWidx, %ttDate%, WDay
    ttDateKo := SubStr(ttDate,1,4) . "년 " . (SubStr(ttDate,5,2)+0) . "월 " . (SubStr(ttDate,7,2)+0) . "일 (" . ttWdays[ttWidx] . ")"
    ttSchool := Trim(SSOK_OrgName)
    ttTitle := (ttSchool != "" ? ttSchool . " " : "") . ttDateKo . " 전체 반 시간표"

    ; 기존 [MySchool] 섹션에서 학교코드 조회 + 미등록 시 기관명으로 자동 검색
    officeCode := "", schoolCode := ""
    IniRead, officeCode, % A_ScriptDir . "\ssok.ini", MySchool, OfficeCode, __EMPTY__
    IniRead, schoolCode, % A_ScriptDir . "\ssok.ini", MySchool, SchoolCode, __EMPTY__
    if (officeCode = "__EMPTY__" || officeCode = "ERROR")
        officeCode := ""
    if (schoolCode = "__EMPTY__" || schoolCode = "ERROR")
        schoolCode := ""
    if ((officeCode = "" || schoolCode = "") && ttSchool != "" && IsFunc("SSOK_AdminCalendar_FindExactSchool"))
    {
        exact := SSOK_AdminCalendar_FindExactSchool(ttSchool)
        if (IsObject(exact) && exact.Length() >= 1)
        {
            officeCode := exact[1].officeCode
            schoolCode := exact[1].schoolCode
            IniWrite, % exact[1].schoolName, % A_ScriptDir . "\ssok.ini", MySchool, Name
            IniWrite, %officeCode%, % A_ScriptDir . "\ssok.ini", MySchool, OfficeCode
            IniWrite, %schoolCode%, % A_ScriptDir . "\ssok.ini", MySchool, SchoolCode
        }
    }

    ttApi := InStr(ttSchool, "초등") ? "elsTimetable" : (InStr(ttSchool, "고등") ? "hisTimetable" : "misTimetable")
    classMap := {}, classList := [], grid := {}, maxPerio := 7, statusMsg := ""

    if (officeCode = "" || schoolCode = "")
        statusMsg := "학교코드가 설정되지 않았습니다. 업무일정 [설정]에서 학교를 먼저 지정해 주세요."
    else
    {
        params := Object("ATPT_OFCDC_SC_CODE", officeCode, "SD_SCHUL_CODE", schoolCode, "ALL_TI_YMD", ttDate)
        url := SSOK_AdminCalendar_NeisBuildUrl(ttApi, params, 500)
        resp := SSOK_AdminCalendar_NeisHttpGet(url)
        if (!resp.ok)
            statusMsg := "NEIS 시간표 조회에 실패했습니다."
        else if InStr(resp.text, "INFO-200")
            statusMsg := ttDateFmt . "에 등록된 시간표가 없습니다."
        else
        {
            xmlClean := StrReplace(StrReplace(resp.text, "<![CDATA[", ""), "]]>", "")
            pos := 1
            while RegExMatch(xmlClean, "sO)<row>(.*?)</row>", rm, pos)
            {
                pos := rm.Pos(0) + rm.Len(0)
                rowXml := rm.Value(1)
                grade := "", cls := "", perio := "", subj := ""
                if RegExMatch(rowXml, "<GRADE>([^<]+)</GRADE>", g)
                    grade := Trim(g1)
                if RegExMatch(rowXml, "<CLASS_NM>([^<]+)</CLASS_NM>", c)
                    cls := Trim(c1)
                if RegExMatch(rowXml, "<PERIO>([^<]+)</PERIO>", p)
                    perio := Trim(p1) + 0
                if RegExMatch(rowXml, "<ITRT_CNTNT>([^<]+)</ITRT_CNTNT>", s)
                    subj := Trim(s1)
                if (grade = "" || cls = "" || perio < 1)
                    continue
                key := grade . "-" . cls
                if (!classMap.HasKey(key))
                    classMap[key] := true, classList.Push(key)
                if (perio > maxPerio)
                    maxPerio := perio
                grid[perio . "|" . key] := subj
            }
            if (classList.Length() = 0)
            {
                pos := 1
                while RegExMatch(resp.text, "O)\{[^\{\}]*""ITRT_CNTNT""[^\{\}]*\}", jm, pos)
                {
                    pos := jm.Pos(0) + jm.Len(0)
                    rowJson := jm.Value(0)
                    grade := "", cls := "", perio := "", subj := ""
                    if RegExMatch(rowJson, """GRADE""\s*:\s*""([^""]+)""", g)
                        grade := Trim(g1)
                    if RegExMatch(rowJson, """CLASS_NM""\s*:\s*""([^""]+)""", c)
                        cls := Trim(c1)
                    if RegExMatch(rowJson, """PERIO""\s*:\s*""?(\d+)""?", p)
                        perio := p1 + 0
                    if RegExMatch(rowJson, """ITRT_CNTNT""\s*:\s*""([^""]+)""", s)
                        subj := Trim(s1)
                    if (grade = "" || cls = "" || perio < 1)
                        continue
                    key := grade . "-" . cls
                    if (!classMap.HasKey(key))
                        classMap[key] := true, classList.Push(key)
                    if (perio > maxPerio)
                        maxPerio := perio
                    grid[perio . "|" . key] := subj
                }
            }
            if (classList.Length() = 0)
                statusMsg := "시간표 데이터가 비어 있습니다. (" . SubStr(RegExReplace(resp.text, "\s+", " "), 1, 60) . ")"
            else
                statusMsg := "총 " . classList.Length() . "개 반 · 1~" . maxPerio . "교시"
        }
    }

    if (classList.Length() = 0)
        classList := ["1-1", "1-2", "1-3", "2-1", "2-2", "2-3", "3-1", "3-2", "3-3"]

    ; 간단한 오름차순 정렬
    header := "교시"
    for _, key in classList
        header .= "|" . key

    Gui, SSOKTimetable:Destroy
    Gui, SSOKTimetable:New, +AlwaysOnTop +Resize, %ttTitle%
    Gui, SSOKTimetable:Color, FFFFEF
    Gui, SSOKTimetable:Margin, 16, 14
    Gui, SSOKTimetable:Font, s12 Bold c1E293B, 맑은 고딕
    Gui, SSOKTimetable:Add, Text, x16 y14 w820, %ttTitle%
    Gui, SSOKTimetable:Font, s9 Bold c0F4C81, 맑은 고딕
    Gui, SSOKTimetable:Add, Button, x860 y12 w86 h28 gSSOK_Timetable_Print, 출력
    Gui, SSOKTimetable:Font, s9 Norm c475569, 맑은 고딕
    Gui, SSOKTimetable:Add, Text, x16 y+6 w360, %statusMsg%
    Gui, SSOKTimetable:Add, Text, x390 yp w36, 학년:
    Gui, SSOKTimetable:Add, DropDownList, x428 yp-4 w90 vSSOK_TTGradeFilter gSSOK_Timetable_ApplyFilter Choose1, 전체|1학년|2학년|3학년
    Gui, SSOKTimetable:Add, Text, x534 yp+4 w36, 과목:
    Gui, SSOKTimetable:Add, Edit, x572 yp-4 w140 h24 vSSOK_TTSubjFilter gSSOK_Timetable_ApplyFilter
    Gui, SSOKTimetable:Add, ListView, x16 y+8 w930 h300 Grid -Multi, %header%

    html := "<!doctype html><html><head><meta charset='utf-8'><title>" . ttTitle . "</title>"
        . "<style>@page{size:landscape;margin:8mm}html,body{height:100%;margin:0;padding:0}body{display:flex;flex-direction:column;box-sizing:border-box;font-family:'Malgun Gothic',sans-serif;padding:8px}h2{margin:0 0 8px;font-size:16px;text-align:center}table{flex:1;height:100%;border-collapse:collapse;width:100%;table-layout:fixed;font-size:10px}th,td{border:1px solid #94a3b8;padding:4px 2px;text-align:center;vertical-align:middle;word-break:keep-all}th{background:#f1f5f9;font-weight:bold}th:first-child{width:42px}@media print{.noprint{display:none}}</style></head><body>"
        . "<h2>" . ttTitle . "</h2><table><thead><tr><th>교시</th>"
    for _, key in classList
        html .= "<th>" . key . "</th>"
    html .= "</tr></thead><tbody>"

    Loop, %maxPerio%
    {
        pIdx := A_Index
        rowArr := [pIdx . "교시"]
        html .= "<tr><th>" . pIdx . "교시</th>"
        for _, key in classList
        {
            val := grid.HasKey(pIdx . "|" . key) ? grid[pIdx . "|" . key] : ""
            rowArr.Push(val)
            html .= "<td>" . val . "</td>"
        }
        html .= "</tr>"
        LV_Add("", rowArr*)
    }
    html .= "</tbody></table><button class='noprint' onclick='window.print()' style='position:fixed;top:10px;right:14px;padding:6px 16px;font-size:13px;font-weight:bold;cursor:pointer;background:#0f4c81;color:#fff;border:none;border-radius:6px'>인쇄</button></body></html>"
    SSOK_TimetableHtml := html
    SSOK_TTAllClasses := classList
    SSOK_TTGrid := grid
    SSOK_TTMaxPerio := maxPerio
    SSOK_TTTitle := ttTitle

    LV_ModifyCol(1, 56)
    colW := classList.Length() > 0 ? Max(58, Floor(860 / classList.Length())) : 70
    Loop, % classList.Length()
        LV_ModifyCol(A_Index + 1, colW)

    Gui, SSOKTimetable:Add, Button, x846 y+10 w100 h30 gSSOKTimetableGuiClose, 닫기
    Gui, SSOKTimetable:Show, AutoSize Center
return

SSOK_Timetable_Print:
    global SSOK_TimetableHtml
    if (SSOK_TimetableHtml = "")
        return
    ttHtmlFile := A_Temp . "\ssok_timetable_" . A_TickCount . ".html"
    FileDelete, %ttHtmlFile%
    FileAppend, %SSOK_TimetableHtml%, %ttHtmlFile%, UTF-8
    Run, "%ttHtmlFile%"
return

SSOKTimetableGuiEscape:
SSOKTimetableGuiClose:
    Gui, SSOKTimetable:Destroy
return

SSOK_AdminCalendar_ShowYearSchedule:
    global SSOK_AdminCalSelectedDate, SSOK_OrgName
    ysDate := RegExMatch(SSOK_AdminCalSelectedDate, "^\d{8}$") ? SSOK_AdminCalSelectedDate : A_YYYY . A_MM . A_DD
    ysYear := SubStr(ysDate, 1, 4) + 0
    ysMonth := SubStr(ysDate, 5, 2) + 0
    if (ysMonth <= 2)
        ysYear -= 1
    ysNextYear := ysYear + 1
    ysSchool := Trim(SSOK_OrgName)
    officeCode := "", schoolCode := ""
    IniRead, officeCode, % A_ScriptDir . "\ssok.ini", MySchool, OfficeCode, __EMPTY__
    IniRead, schoolCode, % A_ScriptDir . "\ssok.ini", MySchool, SchoolCode, __EMPTY__
    if (officeCode = "__EMPTY__" || officeCode = "ERROR")
        officeCode := ""
    if (schoolCode = "__EMPTY__" || schoolCode = "ERROR")
        schoolCode := ""
    if ((officeCode = "" || schoolCode = "") && ysSchool != "" && IsFunc("SSOK_AdminCalendar_FindExactSchool"))
    {
        exact := SSOK_AdminCalendar_FindExactSchool(ysSchool)
        if (IsObject(exact) && exact.Length() >= 1)
            officeCode := exact[1].officeCode, schoolCode := exact[1].schoolCode
    }
    if (officeCode = "" || schoolCode = "")
    {
        MsgBox, 48, 연간일정, 학교코드를 찾지 못했습니다.
        return
    }
    params := Object("ATPT_OFCDC_SC_CODE", officeCode, "SD_SCHUL_CODE", schoolCode, "AA_FROM_YMD", ysYear . "0301", "AA_TO_YMD", ysNextYear . ((Mod(ysNextYear,4)=0 && (Mod(ysNextYear,100)!=0 || Mod(ysNextYear,400)=0)) ? "0229" : "0228"))
    url := SSOK_AdminCalendar_NeisBuildUrl("SchoolSchedule", params, 1000)
    resp := SSOK_AdminCalendar_NeisHttpGet(url)
    if (!resp.ok)
    {
        MsgBox, 48, 연간일정, NEIS 학사일정 조회에 실패했습니다.
        return
    }
    events := SSOK_AdminCalendar_ParseNeisSchoolSchedule(resp.text)
    monthItems := {}
    Loop, 12
        monthItems[A_Index] := []
    for _, ev in events
    {
        evName := Trim(ev.name)
        evDate := ev.date
        if (evName = "" || !RegExMatch(evDate, "^\d{8}$"))
            continue
        if RegExMatch(evName, "토요휴업일|일요일")
            continue
        mNum := SubStr(evDate, 5, 2) + 0
        dNum := SubStr(evDate, 7, 2) + 0
        arr := monthItems[mNum]
        if (arr.Length() > 0 && arr[arr.Length()].name = evName && InStr(evName, "방학"))
            arr[arr.Length()].endDay := dNum
        else
            arr.Push({name: evName, startDay: dNum, endDay: dNum})
    }
    months := {}
    Loop, 12
    {
        mIdx := A_Index
        months[mIdx] := ""
        for _, item in monthItems[mIdx]
        {
            if (item.startDay != item.endDay)
                months[mIdx] .= "<div><b>" . item.name . "</b> (" . item.startDay . "일~" . item.endDay . "일)</div>"
            else
                months[mIdx] .= "<div><b>" . item.startDay . "일</b> " . item.name . "</div>"
        }
    }
    title := (ysSchool != "" ? ysSchool . " " : "") . ysYear . "학년도 연간 학사일정"
    html := "<!doctype html><html><head><meta charset='utf-8'><title>" . title . "</title>"
        . "<style>@page{size:landscape;margin:8mm}html,body{height:100%}body{display:flex;flex-direction:column;box-sizing:border-box;font-family:'Malgun Gothic',sans-serif;margin:0;padding:10px;color:#1e293b}h2{margin:0 0 8px;font-size:16px;text-align:center}"
        . ".grid{flex:1;display:flex;flex-direction:column;gap:4px}.box{flex:1;display:flex;align-items:center;border:1px solid #94a3b8;padding:4px 10px;font-size:11px;line-height:1.35;gap:12px}.items{flex:1;display:flex;flex-wrap:wrap;gap:4px 12px}.box div{display:inline;margin-right:10px}"
        . ".box h3{margin:0;min-width:42px;font-size:11px;background:#e2e8f0;padding:2px 6px;text-align:center;flex-shrink:0}b{color:#0f4c81}@media print{.noprint{display:none}}</style></head><body>"
        . "<div style='display:flex;justify-content:space-between;align-items:center;margin-bottom:6px'><div></div><h2 style='margin:0'>" . title . "</h2><button class='noprint' onclick='window.print()' style='padding:5px 14px;font-size:12px;font-weight:bold;cursor:pointer;background:#0f4c81;color:#fff;border:none;border-radius:6px'>인쇄</button></div><div class='grid'>"
    for _, mIdx in [3,4,5,6,7,8,9,10,11,12,1,2]
        html .= "<div class='box'><h3>" . mIdx . "월</h3><div class='items'>" . (months[mIdx] != "" ? months[mIdx] : "<div style='color:#94a3b8'>-</div>") . "</div></div>"
    html .= "</div></body></html>"
    ysFile := A_Temp . "\ssok_year_schedule_" . A_TickCount . ".html"
    FileDelete, %ysFile%
    FileAppend, %html%, %ysFile%, UTF-8
    Run, "%ysFile%"
return

SSOK_Timetable_ApplyFilter:
    global SSOK_TTAllClasses, SSOK_TTGrid, SSOK_TTMaxPerio, SSOK_TTTitle, SSOK_TimetableHtml
    GuiControlGet, gFilter, SSOKTimetable:, SSOK_TTGradeFilter
    GuiControlGet, sFilter, SSOKTimetable:, SSOK_TTSubjFilter
    sFilter := Trim(sFilter)
    gPrefix := (gFilter = "1학년") ? "1-" : (gFilter = "2학년") ? "2-" : (gFilter = "3학년") ? "3-" : ""
    filtered := []
    for _, k in SSOK_TTAllClasses
        if (gPrefix = "" || SubStr(k, 1, 2) = gPrefix)
            filtered.Push(k)
    Gui, SSOKTimetable:Default
    LV_Delete()
    Loop, % 40
        LV_DeleteCol(2)
    for idx, k in filtered
        LV_InsertCol(idx + 1, 60, k)
    html := "<!doctype html><html><head><meta charset='utf-8'><title>" . SSOK_TTTitle . "</title>"
        . "<style>@page{size:landscape;margin:8mm}html,body{height:100%;margin:0;padding:0}body{display:flex;flex-direction:column;box-sizing:border-box;font-family:'Malgun Gothic',sans-serif;padding:8px}h2{margin:0 0 8px;font-size:16px;text-align:center}table{flex:1;height:100%;border-collapse:collapse;width:100%;table-layout:fixed;font-size:10px}th,td{border:1px solid #94a3b8;padding:4px 2px;text-align:center;vertical-align:middle;word-break:keep-all}th{background:#f1f5f9;font-weight:bold}th:first-child{width:42px}.hi{background:#fef08a;font-weight:bold}</style></head><body>"
        . "<h2>" . SSOK_TTTitle . (gFilter != "전체" ? " (" . gFilter . ")" : "") . (sFilter != "" ? " - " . sFilter : "") . "</h2><table><thead><tr><th>교시</th>"
    for _, k in filtered
        html .= "<th>" . k . "</th>"
    html .= "</tr></thead><tbody>"
    Loop, %SSOK_TTMaxPerio%
    {
        pIdx := A_Index
        rowArr := [pIdx . "교시"]
        html .= "<tr><th>" . pIdx . "교시</th>"
        for _, k in filtered
        {
            rawVal := SSOK_TTGrid.HasKey(pIdx . "|" . k) ? SSOK_TTGrid[pIdx . "|" . k] : ""
            matched := (sFilter = "" || InStr(rawVal, sFilter))
            dispVal := matched ? rawVal : ""
            rowArr.Push(dispVal)
            html .= "<td" . (sFilter != "" && matched && rawVal != "" ? " class='hi'" : "") . ">" . dispVal . "</td>"
        }
        html .= "</tr>"
        LV_Add("", rowArr*)
    }
    html .= "</tbody></table><button class='noprint' onclick='window.print()' style='position:fixed;top:10px;right:14px;padding:6px 16px;font-size:13px;font-weight:bold;cursor:pointer;background:#0f4c81;color:#fff;border:none;border-radius:6px'>인쇄</button></body></html>"
    SSOK_TimetableHtml := html
    LV_ModifyCol(1, 56)
    colW := filtered.Length() > 0 ? Max(58, Floor(860 / filtered.Length())) : 70
    Loop, % filtered.Length()
        LV_ModifyCol(A_Index + 1, colW)
return
SSOK_EnsureBusinessBrowserIcon()
{
    ; Embedded PNG-backed square Windows icon, no external image required.
    base64 := "AAABAAcAEBAAAAEAIAAZAwAAdgAAABgYAAABACAAagUAAI8DAAAgIAAAAQAgAPIHAAD5CAAAMDAAAAEAIAA+DgAA6xAAAEBAAAABACAAeRUAACkfAACAgAAAAQAgABVGAACiNAAAAAAAAAEAIACe/gAAt3oAAIlQTkcNChoKAAAADUlIRFIAAAAQAAAAEAgGAAAAH/P/YQAAAAFzUkdCAK7OHOkAAAAEZ0FNQQAAsY8L/GEFAAAACXBIWXMAAA7DAAAOwwHHb6hkAAACrklEQVQ4T52TXUiTURjHjxVeBHWREN5UYFEXBZVRWUFRBIVZGUH2YZSRUCQFXVQkQc0+zMAiizIIVKbObU43LNTSTdMZ+YEX1fBjynLLElnuQ93ec57/G++7LTQvgh44vM/zP//nx+Gc52UsGuFwOBnAYc55euwby2fWMS0cDm+I9TIieiT/RxDRPSZJ0pYZAqTRH3LAYERAX42AsRZickqGLMuTzS3w6w3w6/Twa3WQOVd7mBDipJIIIaCEN1dDA4zRIGPkWpRIiuYv18MZ1ZQ9xUOSpHBVwHEVQATFPbo7lRSzssbOXqDpT10YiosnJ4tTAb8KHis2EkQiBshQjw+AT/jgSlhBTjZPNY/vO0jjicvIuyCO3PHx5NXkq6fkJMKc8+lZAGVjsrUdLsbIl7CEpg6kkedqLtk1r1Dx0IxBW4/aLADikhSUJGkuANpSfM++SKXFLUi/3YulpzvA0qxgyRY8eeOJAAQnITgXnNMcQG3jANZk2cE2W7B4fx2SMhrBNhnAtpuwcGctuvu8EQhXIOJvAGF1ZhPYOh3YRj2O3OyAY9iH+duqwXaYVFDS0Xp4/aHIPXD+5xVUwMjPINhWI9jaSrDlZTif36Ua80ocYKvKwdZXqfrWbCt8QQnKzMwCTIcFjDYP9M1uVNW74PQEVIASNa0e6N+PwGh147VlCKNBdTwiAEQB1s5vMDX1kdnWTw0dw2Ru6seHHjeeVvZS"
    base64 .= "g32I3rY5SVv3meyOMcA9gtCXr1EAIpOY8+AdrUx9KXadqxAnrlnoWI6B7ha3UcqpMnHoskmkXzFRdoGN8nJ15N2zl8av34oAJElKUZLqRod857mVLuXVUWFJO7Ju1JDW0ouiso90v7iVSmp6SPPMBuMLMyYyz5DU2a20yerfyDkvUqt/RCg0uybOC38DtWYr+htoj9MAAAAASUVORK5CYIKJUE5HDQoaCgAAAA1JSERSAAAAGAAAABgIBgAAAOB3PfgAAAABc1JHQgCuzhzpAAAABGdBTUEAALGPC/xhBQAAAAlwSFlzAAAOwwAADsMBx2+oZAAABP9JREFUSEutVWtQlUUYXm9dprxMNdlFmyZHbcycQQWVMTPNMdMipyaHzEuldlGzdGRG0NRqKMkM1DAc01JQ4cDBoLh05BxRMFBTsRIm8ByOmAiBBIdz3X3ebXY/ORyQ/jg9M+/s933vu8+z+7zf7DIWApfLNZiIJhBRZCAQ0KGeqWPs9l2PIbkbMUFKeV8orwaAz4ioRf4PANAshNjYhbwjSUSSAEld5wShcyrovyo6IYTYwNxu9xAhBL/xgYLh8ZL7+AlyW4+R21pM7iIrecpPB/MK3jPnqL2oyMhbi6ndYtGjyis+AG5GRNNvvAQFFFr3pdIlxmBnvWFnfVDDGK5GTgd0lqgtLYPUd6OmD+yM6ed/EhJ1jeJTUAIzehJofP0tPcHB7tahBJpiNuicu6iY7H3vgJ31g4P1h53dbpAn7dJ5IQSEEIYA57yrgCrgnK6MHKtX5ujVX5MoArftOPlrL1PtoPtxSecGwM7u1OIt23Zqcq7JOe+w6SYBtT1fdQ05+hqTlYAanQMfhOfseaobFaYJ1ao7LGrZss1YOQDOeYBz7gsKSCmfDRXQ/maYtf/KGju7S5M4BzyEKyPGwKmsGjQYrY8OQ/2Qh9G8KT5ILjhXAq2cB9zBHnTfgULTmli9SkVcx/rBFRYGWv42/Dt34Fqejc5Z"
    base64 .= "L9CPuRep6uLVDs+VrUogEPD7mzkP+HoWALRFV0aNR+M9AyHWrKLGAiv9VHyZYlLraOqG3+mB+SeITcsjNjEHFc52w3fOtQDXCASE0WVDoItFqrqxgeijOJy3/Ubv73XS0AUlxCLMxEYcJDbORGyimdhks36O3nRKCwD671MCKoQagzsIFQBArS1u+nBPNd02o4DYk+nEIjJpwHO59NK6X4iNzyT29BFiU1RkExudjvgDVZ02Gb+n4IL3/JuqwpQcO7FhacQizQbJxCwa+nIh2tx+Cl9iIxaW0SmiasaZqKC8vrsIghZ1F1iWcJbYmHSD/KlsYmMzaNI7Nk1QUd1CfSdlEVMx5Qj1UkLhJrp3Rg45rrqC/VBxU5OJDItGLbAQe1z5nWF4PiyV5m8u15MVPt1fSWxEmpFTMd5EbHgaDZ9XSA3XvYpY7+QmASlJerwBmh1TSuGLj1LEUiuFq4gupEMWpyZXk1VEbyyn8IUWnY9YWkQRy6w0+pV8+ib7UtCqHpscXOYtgnPjJOhy2IXuoOBkLXaZLuCHYzXYnFIGS5kTm3aVYfuBs8gvrUXm0Wp8vL0UyaYKHC6sgu30ZVqdcAx5JQ7sOHxeH7R+u514m0uJdBXw+7lcsD4fs1dmY/gLe0TkokMi4btTmLPcjK17ylB40oGt35/GyDl7xcotNjF7RZaY+W4molaYMW1punjji1LhT9lNf02eivrn56pGBAW0RR5vQEavPYLXYrLxRFSKeObNVBGbZMWkV7/F2Lm7sTA2B2u/tGDkrGSxODZXRK3MFMmHf8V7n+SjrLKB1qzPQtOQx9C0Lk4dfp0CUspH1DmlXr4+eArrEosQl2jBmKhkmH/+g+Z9kI55q01I3H8SabkV+HyHDXFJRVgVn4cTZ2oxc9E+xO+0UsqBErTMehENS5ah/ait40bz6TuZc55o9MHAtb/bZGVNg/R4/bK+sVW/t7q8oSXSUdcsfb6ALD/nlNaSP2Wl87okj1v6"
    base64 .= "qqqCNequ1wJSyt4A1I3h78Jyi1DXNYCvFPe/lTEn3SDjFIwAAAAASUVORK5CYIKJUE5HDQoaCgAAAA1JSERSAAAAIAAAACAIBgAAAHN6evQAAAABc1JHQgCuzhzpAAAABGdBTUEAALGPC/xhBQAAAAlwSFlzAAAOwwAADsMBx2+oZAAAB4dJREFUWEe9V3twVNUZPwRBeY52ppWZVm1BGRGDIE/Dgg61lIlVCwFhgqUKSgkOTVKQKQptES22EaETkKdJaASy2bxAglASE2KAQEJeVMgibCBP8mBDXuzuvd/32845dze5G0Kmf9R+M7/ce8/99vv9zu875+ZeIXqE1+vt5/V6fwpgtNvt7oK8VjCfm3LM18Z5YJ4Pj/XkCwgQRQL4lok8RMT/S7AEs5uZy4hoeU9uwbp+0Pt/DNb1vV3kRBStBpm9RIQAMIOBuyBDHnvmm+/dKx+AEkFEywSAQURU7RvotaDnylW4ysrgKi3vRkkpPFXVAbkyZO6dkpLA3NKLuHPhAtwV9q5cNWGiCilgrN+WnuQyOvPyUTlgEFeKB7hSDO7CNSG4OWqtmpw/ty0pFZUDB7ND3G/KHcKVYoDKb437p5qQrutKgPyd0DRtsryQtvQm4Na6v/BVIXyFAgW0JR7ymQt05kqhkvw+U+4QdogB7JDkn+1VeTrpsrbUoSYtt93EXgX4el/3/BxFVtlvWBccsnjQEHZdqlBF3ZfsuP7Qw+wQQUaO8Oc9oMjb9sQbTjEz6ToT6d0CNE2b1JsAmaHdcuLGgz9hhxjYQ0B/rn7sKbm1oDc1o3rUmECRwiCXzrXu2GMmJ9LlH2Vv3wKUrafyIckqxVCDuN8wyKMka5i/WBWunT7LRz7cJGCQGmv5NFbVUeSkuDVd1z26bnLgXi2QcTvmHwEzc/ggx25/GstNq9ZAzlI6dE0EqXE/nB9vMZNL20nXtDu6rrn+awENYa+rYg7lwFB19Pe16pHRyuIbQUO4/sejuGXi"
    base64 .= "VO6Y9SI3zbBwy4d/U+4wwJLMgObRNK1R16UIXd7uowVSuaahetQ41W+/pRI1D43gtjmhjD+9xzhxBLhSAWdtEyqq2vB1aQtfrnf7Z65We7cAvd3j8UgBWsAu6E2AvOu2fweHj7hq4HDuXPgacDQVWl0dLtZ6EH+mDSt2O/Bc9HmMCDuJoOkZGD77KDvqOwwBRi0/OWma5tY0Sa7WYN8tUP3fHYfrQf0Z69Yy2y/jrMOFdxOr8fSybyAsGRDPJEOMs0JMtEFMS1UY9kIG8i82BQgwi/BtACXA25cAZgZsVmjnCpBU1IHpkechpqZCBCdBTEkxEJIG8XwGxMwM9JuZYZxPTsHDoZlc29TZJUL2W+573y6QkGLQpwC5fAqvtmPm6iKIZ6wQzyZDzEiHmJkO8VwqVsQUY+jsI0qEIpfjElLEOCssEXnyv6+qY26Ff/Z9tkD+qL3Tgx++fAxi7KFuYgmLFJDGtY0diDlohxibpBy4C2OtvGpbqXKBuWtnBbwf9CEAKLY7jb5a0rrJJaal4gcvHVUCpdBn38yGGJ/sa0W6z43DrISOS0L8sUrzegDpyglQX9tQxv6vrhvWy9nPSPMd0yEmJmPC0mw5LZVX9l0L7gtJVW3xCzBgiB0YkoaiCqdJhFoP/oUuWXt3QNonnk4yHJCQ5GpWVizYcM54yPhy/5pYYbRK3vcL9Ts3IRmP/voYGpyuQCfk+0BvLfAXnb4yj8WTByEmJRuYbIOYZIN44gt8mHCpq5jaLWBYInIhxpjyFazG7x5PhGXlKXZ7jPxAAb04IEWU2J3IKqhDdtFNA4X1yCqsR/a5OjhbXeaFpQQ0t7iMfH9e0U3j6Ds/UVAHt1tTtc0CJOddAr6vULPvfkT33gKZeLa8nqM+yuHLlc3YtLeAV2zO4eLLDdiws4Df3pjFyz/6mn8fc4rLrzTypn2FvD72NO9ILuf3d5zhI7lXcba8Dr9alsqf2co5r7iG39qUZaxY+TbU3m68"
    base64 .= "mDLfLUCGR9Pxwls2toQfoFciD9PPf2ejR+bso6N513jkS3G0LbGIrScqkHLSjtrGdn5y7n4e/XI8zV19lMPWfEnrt+fTpMUHaI+tjMfMTaDIv+fQtGWphDuduBURyTWzf8mNS95mcrsNdvM2lFHb0IqQJYmUXXid7w/+mCbMj6PxryXQV/nX+I31mTxvVQovWJ3O86PTuKG5Hcs/OM5L/3ycNn9eQH/cdopGztlJoStt/HpUGs9adoC3Jp7nKSuPkOsPa/j6gz/ixoh3+MaIn7F+u7VbgMfjCfZftHW4MT5sL4VH2Tg04hDNXWXlKYvi6N1PTvKLb+znqYv2ccjieA4J28NbEs5w8Ks7aeQvYsnymwQKXXGINmzPZUe1E4sibawTo8TegHc2n+DmRx/nmwvDuTUuntvTDqtXOcknv0NkCwYTUb0ckH3alVTIM+bt5pxz12AJ38sjLDFUUHoDaz/5Fy+MTuY312Xwgigr19y8jY3bc/iD2BzeeaiQJ8zbxdv2n+aSS3UQT2yg97ee5OiNR7ArowzO8N9y1VPBfHPJUr4dn6gWpOQjIof/y+g9v6LuVUs4nmeHNbMMLa2dOFdWhdJLtbjw7xrOv2A8Ys2RffYqir+tgcvtwRcZxdjy+TfYuicXKVmXAdLRnpmJztNnjS8lZuU4EUUqAV6vtz8zf+lvhXxAGLh3QIpVixnq3HTHdH6vETXZZPkl3vV96BOxiZlVO76vAFBFRBv8vP8Bwgy7pHVRp0sAAAAASUVORK5CYIKJUE5HDQoaCgAAAA1JSERSAAAAMAAAADAIBgAAAFcC+YcAAAABc1JHQgCuzhzpAAAABGdBTUEAALGPC/xhBQAAAAlwSFlzAAAOwwAADsMBx2+oZAAADdNJREFUaEPNWXl0VdXVP2GsEsBWQVBQUatfQQaBVIYkTFFAtK21DoAggvpZ2g+tS5ChsmSMgCgzyKgMhpc5YSxikDFYkaFFA8EkLwEShpDh8TK8"
    base64 .= "e89vv6597r3v3TckpH98a7nX2u8O7+5zfr99fvucOwhxC/N6vU29Xm+zujw3N7d58Lm6nIia13c9/2/fN4+bBmO6pWmaFkVESwB8J6XMl1I6pa47pS6dUupOdfz/7JDgbSH3DyDb6/V+RESdg7EGGDMHsMr7MzUAGoD4YNzKeLgA7LcullLSz81tRJK9Xm9EAAFd19f9XIHbHYBFYr49+0/wSSJqGAEiQgM8JM4OJMz1dbkEAmIZJwDU1tb+jyIAYHNDs281qldWkF5RSXpFBenlQV5WTrrLFRJrA0C6u4q0srLQ2GAvKyNZ6yGp6wFtmKOwmAu3iZQyr0EEOBM3b9LVuGdR1K4Dito9hKK7Hwz1NvehqH0n1OacDxkJNnfGLrrY8QEUtrkfRW0fVH6R49p2UvHG/oMo/NU9KGrbEbXnc1k6HI8gAidFZWXlnbqulzeEgOp89z7KEwL5ogkKRDPki6YoUG7t81bA2aIttOvXAwiw1WR/RwW/aAVuw7i2mRVLHG8cN1dtsLs+28hqsdoIICClLGb9t9V1vbKhBG5M+9DoPKIlnBEt1da/H6n2ueOSgcPg06+uq1jPhTwqbNsBeSICBRGtfLGB3oqYECfF/WUSN6H61g0JMQFFwsR7lQm0kVJW3JIAoLJZHPOUAhjasd+ZYOl70xVoi7heeoMuPtrNR165MN0P3hyBJri5PdmI82ceUuqhBFwuVxtd129JgMFr10upsPU9Ridmp/k24Pk8AiJSgXQ5DACq6D0eKo6JM2VjxgjjWuVmOwb4Rri51WFkHjAA6wq4ZXYC1xo8Amzu/QcoXzTydWonYToViNtR0Lglas+dVzFs1156FT+Z4BUBX7yNgGiupOXatNUnGyvzuq5LafwoAiynIAK3HgG28vmLVBYt7VugTTeBNEbRA50ha2tVTOnkGQq8U2U7WG528AKVn200Rs3KvGG6rmma1HWP4mCSUrPQf1MDbFeffSFQw0ESYuf/S0Y8"
    base64 .= "r7JYsWodGZm/PQBwgIvbOIYqlq9Rfdgzb+LXdF2v0XW9NphAwyXExVRdTUUdHjWmzyAw+ZauTQIVK9ag+vh3lCeaqOz6rlEjwHFmrLhdjU754mUGeP9cbxUtK4cz72YSMhyBhhQxW82Zf1NBxG2qUwOMoV8uXJ+medv4NpTFL0LRPQ8rMjy3G1uhtgyY/YK5vTEr3gfeN1WaRasr025qmnZDEfAX8a1GIHDZZqvctEUtYEbR2d3IvlMVKC9AjRVQBsjkLnZ8BMXRcSh9ZTxcU2egatFi0lavRtXyZXBtSTAKlvyZ1xV4lWkmUKtpnquappXwSJjEmGBwEQcTCB2B6/87ya5/sjLOkrIy7GzdjkpihqD83cnQ0lOJCnN58lXxbB6uIyI6e4OQV2Ocs92oBRBgvWuaVuXxeEo0TSvjsbDLS+HVdZOAXg8BcwG7HBWLfLWCGtq1QBfd92uUvvVXkrt3ErlLfWAva0RfnXXRx4n5NC7+FKInHqL7//QPajk4E78ckokjZ64bBPx92WceJR8moGlataZ5AmYg3FpCfmfwnitXqTCynSUPcja6HVefeQ5yR4aZV6LLHqLEw1dp4uIz1Gt8FrWI2wHRK5FENweJ7g4SPZNI/DaZRGcH3llxRsXA3o9FwK9/HgGegSzzF3ewhOorYjb3198Qa9rZpAXK3vwz6MIP6vwlD9GqzEJ68u0jFBmXSaJHIonuiSR6J5Pol0oiOo1ETBqJWJv3SaH2I3bSuSJX8AjYR8FHwsi8jYB5Wx0kofoJlE75OxX3jQbl/qiOD5yropEz/0mRgzNIdHWQeDzRD5g9Nj2MmwQGpCui3cbsp+pavskLeFjxEfAVs7EKW7LyXdvgEVAkso/5gA+ZdMTIMMuiXxoYVARnOSaNmg7OhOifBoOEn0iEnYBFqIsDo+ecULMQENKnQULq7FZVqJs5i4SB1xqBemqArbiKaOy8UxC9kwyZRKcqMAzMB653Ig1/7yhmbfyR"
    base64 .= "RNftvv8Dsm8nwKQfc+ATB89UgfUQKCUlI1M+gRKy3UqEHwEe3uLr1XTvH/ZCdEkg0T/V6DiGwdkBpXGxYtKSUwpMt7H7DVkFkLDImuB52zeFIqJScODUtZB68N//24rX70HrQB3TKFv6ocskHttOIsYEbwE3ifiOuyViVWqeksSJc2XUuE8qVF2EI+DzDIheSdTu6Z10+VpVCAlf1u3gAyTEtxLkqlNCbB+yJHgqNMH6M28bAZZU72RkfX9FxbDN2vQjqVGzsm2TTwQXMoOPzYBqr2sCRb91gKRUTw+hJIx6CHiw90mI74XCzUKsSbbfT8sm0cPhB24fCWu/Xwo1H5wBZ8lNFaOeYQGKej1LxfpGzCTBBIz6sSWkcwL95ZPTZnxgIi3ZGB4wAnXfTnMmNF3SwyP3kYhK8oNVW6OI1TFnPyqJOr2wFx7NPy2ync2voGZcN32SA0YtoPitOumfDi7+9TsKVGwQAbMmQqZRg0C4aZQt75KLmg5MVxn2E7Bl0zr3uIPi3jlsTIlBbSz88rxfSr5YE7w9GexPJFOTPik4dta4JQkmYXfGq/NCpiQkZchrFbaUby6Z832qQYKdMxrsnRPozx9/H9IpS4kteuJBEo/xLBbUhtWmOmee77Gd7h6xkwqK3eHqIYDALSREtDYzH40eT0Sj2FQyPMXc+j0iJoWa9naQ4+uiEAJWO7lFldR26A5E9E2iRjHchr2dFONcTKrRz4BUEl2248UPjqvYoPUhmMCVOgmwV9dodM5ZQTnOCrUN5zkF5XThYiVXXkgndhIlN6opJ7+czjnZ7W0Yx9yH1Q9fV1DsqhN8AAGv13tXOAkZHRsSaJDVQ8Bo67+34DbsHiihOorYZ6aWbSd8+g5nPA2GNRXjn6UC/wLV1GpUXeMJARvO660B7qToiovempWFeRu+U8d/XXQQf1t8EMP+LxMrHKfhctfSc5P3YNAbqYiekIL+E1LQb0wiXpq6B+6qWizcfBKz13yL"
    base64 .= "95cfw+yV2Ujaf4HeX3YEA95IUczP5F6jQa8l46GhG7Dgi+/VudfnZqHn6O1qzg83+mEJqId6270QZ0KXoF6jE9A6ajnEwwvl1t05eGZSOgZMcKB17Gr57qeHcO2Gm8T98XL8rH1YnfwvrEw8gxUJpyhh7zm4qz3o/cp2iAc+kp2e2STF3XPkrLXH8eKUXfKO2JXS49Gpw9D1svsfv8DkJYch2s+Ve4/mY9T0vfKO2FV866kAVx/NpqvjxuPKy6PAL5WZUgiB4Bpgy8kvhXhovjx25iKNnLoLfUZtReyrX8rfTUqT9z75mZy2/DCul7lJPDBPxm84juzTl+jIySI6fMJJ2acvqjYce3PQqt8yufPgTxA9PpGl5VUYPXWX7BC3Rj9xthii4xy5MePfKs3ioXly9pqj8o3ZX8l2Q9aoN8Gu1esoTzRCSdxwFHbujp9EBGpOnfGRqJdA1rdOiE6zZGFxOWasOAhxz0zJx6Pfz8C9Q1bLqUsOKDH3H7dNdn9+I7r+cYPs+vxGdHl2LQaO36ZAbdv1AyKf+FQm7cuB6LpQFl9z4c1Z/5Dirun64AnbEPXyF2gfvQxPvZ4A0XGmPHH2Mo2Ztku2G75e8vcAJ7/he6Qbar4/hSsvjMJ5IVB1NNsnJXsN3BlMgLMpOnwgzzuv0/iZuxD9yudyyISt8tmJ29ExbqV8O36fnLPmEMZOTsXEeXswcnIqXpuRiYlzd+Olvziwfc9Zysw6j8iohTLt63MQXeZL5+UyjJm2Q7bqFi+PnSyk4msuevODnRgxYRsyvjHeow4av0VGDlsvKxYsRgG/MOjUGYW/fgzFTw2HOymNH+aDJVSiPmTzd1k7gdKyKmrWZa4cOn6zbNljvvzk82N48d1kOfzNreg4eKmcNH8PJn+8D91GrIRoM0UOGvc57huyFKLDdDl07OdYvOkouv9hNUTbyfLOvoukuGuK7Pvyejz1+hbZYfAS1UlpmZsG/mmdTNh1xletG1NP"
    base64 .= "YsuBPLjfn45cfle6cbMaae1yCcoXL4WsrvG9hjHx/qC+kUkpEwNnIW7sFH7V+UM5YPQGuKtrqc/LazFwzHrc8duP5FsfZhoy2fkviFZv89sDfLA0C6L9FH5+UvEL1h3Ggs8OYc7qg1i19VtkfJ1DQ17bjMiec1UHuQXXSbSYJH/z9DLMXJ6FGUu+QvyqA9iUcZoqra9AzVvjUv9ByGvRGmUfL1Ht2kcAur7G+ko5WJ0AAkjU1BivTNgmzt6B9xbsRty4TVi04ZAisHLbcfT8/XL1CWjp5mPo+bsVKC0zbqnD2d8+2ovBr25Q17vcNfTCOw48/sxyPDpsCR4d9ikeGbQIT074ApyC6vQddGXkKFx5ZSzc+7NUvA0bw/VqmtbL96lVSskfj8MsZuEWHnPV1Y3zxrODoYT6ln/rGvt+OGOZBJu9Hcap6/paH3g2r9fbWkp5MngkLOfV1VhhjVXYOKck6vu/vrtHBdp2vS+G3/wpt/ZD43zxZuYh5SGv1/uLAAImiV8CSFdX/UwNwJclJSUtgrEHGBE9B2Anf8aUUrqllFU2r7bvI/A/w3Xdfo3P9TrOqzYD/6tW1xrn3ACcAJJ0XX86GOt/ABvKlkjNHo6cAAAAAElFTkSuQmCCiVBORw0KGgoAAAANSUhEUgAAAEAAAABACAYAAACqaXHeAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAABUOSURBVHhe7Vt5eBVFti8W2RIWBRVQHIfl85NF4LGFKKs+RVxw8Ok8HGfEZXAXHRAcRETCJksEcQXCpkJCQggkLBnFgKxhD4JAyE4WyL4n93b9zn1fVXX37e57E4Jv/nj6vfNx6O7q7qrz+52lqm93GPt/qVs8Hs8NRPQggAUAojjnuwDs4pzvFgp960fjdZXXADDVOKfvG227Ab1P/RrLtT59GscAzGOxD2/fws4IIvqQiIY5cTVIiOjv"
    base64 .= "RHTe8zsQAMeIaLwTo18pLS29CUCs5WYP55x+q0pEViLWE1FzJ2ZTdPCnfg/AbappJhEAfqiTBJFH4iKfDn4nCs4lCwA2OLEzzvlr+kmfG69LNc237f+QisgWomna4yZ4j8fTinOed03v1wdOEGcokWXfquRV5/11qdmH5V6jf1u/fsZ39qWr7ugzHo+nseH9Cb7erwesQw3BdaqzH6eKa35Nv2b/mkaacJrDcaRHgdvtHi4J0DRt/TW9X4eKgSo2bqYro0YjL/h+qblDRyM3aDTygtQ2N2gU8oJGyW3ukFHIHjwEJR/NhzTST59ChVT/sJdyh4+knMHDkTNkJHKGjCJxv94v5QyR/ZHYF/3L46DRyB4wgPJffkuEO2mqPzhJ0B2+wIiAQ/UT4C8aNAnenV9Amc3bI40xU1N1dbYZ+5cYQ974CRKkb78KfM3JJEoPvLHOfowxrOetbeVhG1QUqD4hI8Eyho43ziDgbP0E+FchlTvj5YDpLBDpjVojo1FrudWPyTxuFKjOsdbS2LKvw4R9fvt0Z2RR1m1dkSL7tfZp7pPqU6loy2jUBumsKTKatEDllu2WviVw6GqOo+M99OsJUHMrFb03SxKgjPAam2Y7VuQoEAFIZ81QfeyE1UNSxbFWUkrZfQYqUgUoC0hbP14iyAR/QytUbd9pB688bxBgkiBTgPMjv54AQBqcc99/So96PX0NZTcg69au0MorbATIwqVplHv/WAuhdsBpzEuGdzwdfLMAVO2It6YVONeswH0I4Jwn/moChMGu/HzKaN0Jaay5aaQ1AnzAN2otwQmQ0lB91pEHRJT/15cUeAGUBSJNplGgmV4GAWrfaGuK9CYtUBW725pSCqxmgLYR4UuApmn1EqBXUpsKqfzXHkpjjZSBFuOcBKQ1CpRqEFAwfabylAhPOReIVPqQVM47wtzo19Iu+kqVteQGpDduhqqtsb7glXLONfVPM0kwCQDnR40IOFc3AX5mAE0RUDR7"
    base64 .= "HhnhajPaDwkyX5kwnKEiMloRoBNZ/uVqvZC29IKWAHXQtoiQ/VIaaya9XxER7QVvyXcBWNM0QYD6z0uAJEGfBlUEgPOf6ybAj+pey3voCVsBNEBLA5XaSWAtkdYkELUXLpphXxG7i1JFGIs00oE7iVQRJgmQ1V+AT2WNUf5NuEkkLMB1z2ua5naL/2QY+CPASAHg+mqArNaVlZTVqbvKQYfXDQKcQNJYE2Td2RO8tlYaXnPyNKUFtIMgQFZyA6yTAFkHDDKay6JbvuabesJeodc0rVbTNJeA77jGToD/FHCGvvdYjFxz/KScztJZK8NQG2DD89bCJaIlb+x4abg7O5eyunTTZxDvdCfAGvXCmPaMCEtjLUQfVPZVmPK8KKK+05xEr4Ov1reiCniv0TR7ClzvLCCk9MtVet5aQTunLQFG7QsA4vqS+YtlAmUPGqaKnnG9fq0izKj8BgFiqmspF0aln35ZJ3gj73XvC/CVmqbVyDpgTQGdAG4UweutAUIKnntZX6wYxutFyshXh/czZFsTVO5JQOErk73k6QVO1hB5r1gotUKaKIisJVJZCznNCvAlC5bapk8neG/0azVut6tM07QSsa9I8ZsC5izQ8AgQCxaAcvoEIY01NqdAAdact/UwFsdmgWQByAzsiCtP/BmprJEezk1lCghwghCxn86aqNmgaVukN78J6c1vRFqzFih+b5YFvG/YGyIrn9td4XK58l0uV5GqATIqTO8bBJgR4K8GOB8eDBVW1GZmUUbz9khnLUyPW4Fb00ASICt4cwlSPAgJwGksAFldeiDv/odR8OpklIR+ShVR0ajet5/cZ84QUlOIsrOArAxypaXLtDEf19UjrtfzaqbTi7271u12F7jd7gxBgFtOBEb4i61/AhocAUIqYnfpIayHrq0AGnN3gIwQw7OZbTtS7r2jUPT2VJRvDKfas2eJaqpkf/6kmgh55cDlMrXklj94GHb4FD4DvJQqt9t11e1254pI"
    base64 .= "0Nus0WJNgesvgkKKPpirntTMAmYsToQ2EedIzBDZfQZS4dtTqGJ7LGl5uU6MVAui5Kxy2nEwD6HhyfTK4tM0ZspB6jsxAbeP24WAYVux/UCOvNZmh50AfbUnvS+k0u12l7tcrmq32y3z3wHeJMASAWgYAcYCaIxaAOkEUAYLMD2d3e1uFE+bgerEow64RLlFNbT7cB7NWXMej007RF2fjqemI7cRG7AF7J4Iktp/s3GMmavPyfvEj5n+CNDU1OYNfxHuErTbJULfHv66NrQG+FO1AKqirM495Do8Q1ZrAbw55Y15lCojtxC5akzAVW7Q3hP5NPPrs3Tfq/uozUOxxAZGEeuzGaxvBLHBUcSCo4kN22rXe2PQNCgaiecKZT9OO3S1AjNSQJ8CJXBDbAToK8ZflwKCgOpTSaQvSJDRuCUKnp2I2qPixYsSEdbCy5MWnqA7n9ytQPYJJzYg0gt2uK4GYP240fAYb/ugKOr6X/FUWKZWjU5bdG+awLzF0CwGxorIFvqG/ioChJR+uZqSGcOVMY+h9vgJE/iFrAp6/6uz1OOpeAVWhPOQLRKMAhZjbq0q2kzgpsYQGxEjiRs79aAawPkrr60OmCDVqleB1+uCOVvY7nemQIMIENNQwauTqWTexybwxF+KacKso9RMGN0nQnqO3RdNjQRw3bsSYJDhfV8SvORYCBAqru8VgZlhv8ji41MLvNO1McXJGcFKgmUK9EeAGQENWwm63URXryiPX66kv3x4lNjQaGJ9N6vwloZvg/Sq9LxOwIitdPv43WBB0TBD3ALUGgX2KNlKLDgGrH8kYvbnWh9+nGpJB0WCToRq01TBVD+RewnwPg438GlQiPglMGTtBbQasQ3S4/daipgOQKlOwLBocQ32nrxKQybtVVXe6Wln/jsjZNAWtBm1DRczy6QNTrt81wV6KuhRYVkGm/fYaoDGNTUL6Oz4UxH+WVeqaMiLCWC9NhEbKvLbDt4KzPC+uK7NQzFy"
    base64 .= "+XoquYQai7oQvMVGlpMMZ19y2zeC7vnrHlTXCBf4e+ujkyDBGulgI8VGgi0CGlIDhHyyOYVY9+9M4DLHdTUBO40fuAX9X/gRoogJEXM76xVuetsb8lZCrGSI7TaVOr0i8OzcE6oewNdGXY31gY9aC+F1FUFRfIT8be5x6Ql/XjfDXahxLD0XiQkfHdONBmkap37PJ4D186aCShdH2I+wkrENcrz7oon13kShEcn+U0EvimpKtP4o6n8WaHAEKO+B+r/wo1rI2AgwvGcpeob3BBl9NtHcDefNAiZEpELToCg9jRyh7hMNwvuisOpjDo2iRoM2U8LJ/PqLohkFxrsBXwIa/LO4kKtF1dRarOSE0VYPW8mQ+9aVXbQoeohKuGzzmJD5G84T67nRcq09jSQBYi1gLapGhA3YTLc+HIfL+ephymmvUO/0aLTZSdAjwHwxUk8RVG+Afjqdr+Z4WfVVmEsVYSnUCloey+ovpkckXSq2GSpSQejQV/bWkVLeqdE6ozQyIkFExT2bETwpgTSuotNpt8b1N8MmePt53eEOAnzAKxWyIipFre5ML6vFjhewMwqiiQ2Jog6PxKKkXD0fOPv8JaOMmovrRTro9/tEgVALQSoSxHEMRARNWnRS9uVvkaSruf63qpOAa6bACwuOE7snXAduiQIDsL8UGLCZBogZQFnot9+lEcmysNlTx6gFRi3xqlkLJPFbwXqH4/PolGuR4KPOGlDnSlAYLkJswEuiAEZ6vWsYbBhkeM4KpG8ETZidWGexEmkgZOSbB9TToQ8JVrCWMU3CY8CCIqnx4EhKOJUv+3KOUZc6CagzAoTkFVbjhlHbIQkI2qJC1qZGm9ha9nt8i9lhZ+s1TEhKdgW1Gi6WvOIBKspXrWOZbfo4Q6Mk0W0fiMW5dLFS9K0H/rTBKSA6FDNA77/9gPYPbkeHR2NFXlOHR7brGqe3xcHbtp1uGhNDfxwXR6eSRQGs3ygha3dmoOMDMdR+7Hbq"
    base64 .= "INTsy+h7G0kdq+sjsZDnHhXjxyEwKAqLvjtfL9lW1fEeviYBykBQba2bCkuqqai0xqGizVDvcWFxNVXVunWDfKuwU4WUVtZSoU+f/tR6jbKjsLSaXO5rj2OojYBrvR0Wqj47ul6p3/NWNVab/yvxU2hN9bMSbFAK+FOxDpeE6CtEK1Bxrk7105dTTaItYNR4stFP2/VVf0MbTIBTRJtYz7v1T9Bqat1S/V3rT651XVW1i8rKa6jWZe+zutplI8Ll0ig9p1Sq+zpC39BrEyC/AQJVVLko5OujmPje99i2L1UOvz72F/QYuRKrtySh59ObMHKSekd/MCkXI5+LQtDESPSbEI5+z0Sg74RwqX0e/wavL0yQ4fLNjguY9/VRzF9zHCGrj2H+2uMI+eIwnblUQK/M34OO/ZYjes8lOVZ6Tgk9NWUn2t77FbqOWSOvFe1XCioocMRKdLh/FYpKLEtinSJDxLETfIMIMObocVN2gN0yl7PbF3DWfRFPupiPVdFJYB1mYeGaRDQZ9Bnv8nCYHDfy+4vEbp7DO9z/NYa/FIVhL0ZimNi+FIX7ntmEact/kgQMeW4z2K3zOOu2iLMeiznr+jFnN4fwddvP4ZkZu8DafcAj4s+LBRz1efo7sI4hfMSkaNz6wCqwDnP4Z+GnUF3jQuMBK7SA4M95YbH3BYsYoPr4CSqPiETlrnjw6hrbt0gNJkDI6QtXwbrM5Y++FY1te1OEIdo/Qvdh656LYJ0/4kvXJyIw+HOtx+Nr5Q0xPyYTu2m2tiDsSL0VMzmjCAFBK3jP8et4/KE0sLuWaA+9Go3KahfGvb2Ns5tna3uPZeJSZjFYpzl8wF++lf3vO3EZ7LZ52uBnv+WFxZVoOeQzre19n2uFxZWyX9fFZMod/aB8aXNBfw2X3W8w3Nk53tdqdRDgsxIUsir6DFjb9/nyjTLsEDj0U9z16Cr897TtYF3n8SXrEhE4dAXv8dhqecPWPclgt8zSBj3zLWas"
    base64 .= "+AnTl+/D9OV7MX1ZAt79+Ad8Fq5+zHC53NQmeAXv9+d1PPVyMVj3hdpT78rvfPDIG9Gc3Tpb+2T9EUTGnwfrNJvfO3GTrI6JP+eAdZ7NB01YxwuKK9Fi0DLeNvhTXlSrEXJzKKPznRJ0wQuvomrHLmT26IuLjKE4ZKEctz4CxIfDPgQsWH0IrM00virqpDTuzjFfgt0xm7MuH3LWcz5fuu4IWgct17qP/VoaePB0NroM+5TfPOJTtBq8FAGDQ3mrIaEICApFi17zMfqljdKQ8soaajN0Ge8zPoyfTckH6zZf+9M7W2Ufj725hbOuIRprN52/OCsOdz8RBnb7h/zZGXG4+/GVYAFT+ZJ1R1BT60az/wjV2gSFcrHUKn1hkgSb0z8Y7vwCuC4k4/Jd9+C8eK2+eNk1CPCzDhCyaM1hsMCp2hfhqvC0GRrK+41fxd+Ytxusy0y+dO0htA5apvUct5LnXi1DXEIyvos7ozRW3+r6bewZhMeewS8pYs0OahsUyvs+uZpn5JaCdQvRnp6qCHj0jSjOOn+gPfDMWvx0PINOX7hCo5/dgFb9P+Y3DlyMdxZ/DxHOVwrKqVn/RVpA8Cf8yoV05LXrqH871AKX2A0yElKbtEDB85PAy8vrSgHzS9FEfwRs2nkOLHAKf3thPK4WVYJ1fp+/8tEOHrHrLNjN0/kSQcCgxTz42XU8LPIEWMu3wO6YAXb3HM66zwLrNB2s6wdgPUO43LacjPGTN+NCWgEC+s/nXR/6TPs2Ngms+xxt0JMr+b6j6Rj3ZiRn7d7V4vZeNOvIniOp+OqbI0jLKjTbsnJLiN0xg9/xpzCU7t2PTNZEfq9U9M9ZKF/3DSr/9T14WRncV/Pl90xWbBYCvpcEANjoj4DsK6XUvPdc3rzXXK37mBWctXmHxx9MwfqYU2AdpvAlaw6g9cCPee/HvuBpmQW0cdspvPfJD2Cd/qn1euwzhO88g7EvfwfW/l1t3OsbsXHbaSQmZVG3"
    base64 .= "B5dB9MU6TuOsw7ucdf4nZwHv8HufCcOEKVs4a/sPbdOOMxJsaXk1tRm0iLNb3uXnLl2xFdcdCeeRX+EifvqU+ZFF+frvZLoKLflqJS73HwpeXuEzHQq8AFYYEfCCkwCDhHUxSWjXew5nXd7jE2dslQYsW38Q7Ka3+ZKw/QgcsADdHlzu9dbhVLDAt/jT70TItveX7QFr8poW8qVcA0hZv/Uklq7aj9C1B7Fs/WGsjDiGjdtPU9KFPBr32iaw1pN5+I4kRUBZNd04eKEc//WQOHyy7hCWhB1A6NoDWBN5HKs2H6Oy8irK6z0Q4pVdKmuFnODRyOj0B1kTSletlWNacVn+auQRSQAR3cQ5L6uLhPyiCkrPKjLsp0WrfwILeA0Lv0oAu2smOg9bJH9xEbJg5U9g7DlMW6w+Wn4jJA6MPY8pH3s/Yq5P7p+4AYy9hA0xasYQD2H9n/gCrNNUsPaTwdq9BdbuTbC2r0sb2G1TkV3uIn7xIuU+8BDSW7dHatNAZAcPQ+WO3bJPJyYdZ6btj6c4p5n+CLAabPyWJ1LjQGIqZeYUY+fe85RwJMVgls5cyKWY2FN0ObeYwEHnU69iV/zPSE7P9ylEThXnj/+cjR3xZyg7r0Q9IOkFb39iKh04nkYHjqfL7f5jSg+fyqSaGpf5qObKv0ruQvVa3Re8JsfQcf7dBC/E4/E0M/5kzmmYU/2Jv3NqOW059tOXU/1df02RD06a+oBL17r+ZshW/Jzi8XjuBHC5IST8FlUvfL94PJ4OTuymEFF3IkqSVeLfQsT1P6n9u9XAAuBAZWVlJydmHyGiACJaLL6IN27+LQuAYgAfeTyepk6s9UpNTc0fiWgagJ3g/CznPNWq4BDbNF2t+8axP/U5p2mabIPcF+c1xzi2e639p8jzgNkurgWQAs6TAERyzl/1eDwdndgM+R++jMNNAwqIzwAAAABJRU5ErkJggolQTkcNChoKAAAADUlIRFIAAACAAAAAgAgG"
    base64 .= "AAAAwz5hywAAAAFzUkdCAK7OHOkAAAAEZ0FNQQAAsY8L/GEFAAAACXBIWXMAAA7DAAAOwwHHb6hkAABFqklEQVR4Xu19d5xWxdX/PHQpKpio9N6XpYmiqNhiSdGYaExiokmMJnn1jYmFDllgWXoRFAtFFKVXRTEqiBGRaqNJ28ayCyxLW7Y8z50z+/ucaXfu3LnP7pL83t/vj3fg7HPv9JnznXPOlHsvIf/r/tf9p11FRUU9xlgDpIqKioaMsUZIhfLXoEvNewwPxC8s5L+nTp3CeIq4nxkvWZ6mv8wnkBb97Lzw3vAzyzbzrqwuPBzbpMq18ztlxHGEB/KTdapn9/X/c8cYa8oYewgAZgDAx0DpPkppNlCaB0DzKKXHKKX5ijz/ukCS8i+gnlfgeZ7y88M87zil9Dj4aXQYUMjX/iKtGY6/mNb/lfnLcoJ1EOVgHXQdPY8WAC9HxMV0qj5muygN5MfLc7XFqMtxALzWcQJh1C+D5wcA2I85APA1ALwDAKMZYz9AYNg8+R9xnuf9BACWA8CZiv91/88cA8hljM2qqKjoa/Po/4rzPO8+xtgOsxJAKUOiNnle2M8nCMTxKPMoXidNUzklL5OTZ1w7652MzPyrUJZNnhf2MwkwT0WOcE4yDwDwgcBYBQAsY4yl2Dz7j7iKioqrAWCxLhCgwq9QRGUraWy1KaqcJGQyu1pUGRM4JQmvLlDsOGb5/NoozxFXD0aAcgBIr6ioqGXz8KJdIpG4GQCyZQE+4yshPbocFQ75OajKzJN5JR3NZmca/pFlRMQP3V8MVTcPO759b5ABhM8YYy1tXlbbUUp/yRjzMNNAwVHXBiVlSFUoIt9QuJI0UUCoLB9JPJ0rruUXyt9BnucFwVWFfCNJtzNCPZh+8leC4Fgikbh424BS+rBCVKhSUeSqnB3HCq9Kh1aHTEZqJljqKFI6RZErnssvGVU3fgQ5gcrvg34SBKfi8Xhvm7eVOin2eSaIZr8Qq3C7"
    base64 .= "IjZVFl7deHYauy5R+SS1R6LSRPhXFuaiqPhR/pVQlQaNJ0BAKeQzxprZPI50JSUlzQHgeGUjP6Q/rcZEVjJZo3UY/iaJp+KaTE+WbzKqSjpXHNuvutLMkT4UpzqEIHcAXUqCLRUVFbVtXjsdpXR9UubLTteS4T9IoQ6sShlViROIH/ZT5YZAHaBqliMpeZ7/PoX6zOEnQZBm8zrklN6vkrUf1fEciY5R6YpvjmA7j6g0yfKrQti/D1xH20wy25+EAvVwXVchj6qSXCeIM8Y62zzXjjF2CS43Oke/qzIuvxBVJY5Frs6wKRI47s6zR0SlFnqStJWSQ8L4YW5Lni8AqWsVz057MWTkI/m61ua7dpTSP/DR70jsJEdDAgyww5JRVNwof1e4vA4xrLI8qkqOsi4674tNF0WuupnXaJ9Ioz5yVgCU8iXeSBGZjKmusIiKhNJWlyLzsMqIjJecQgByUXXyNutjSIdQObbksO+deTrqYt/7xNeOAeA1m/c47bsOA1FXOBK6M7bvHf5JDSArPTAWSehsv4sh1IahelwsyTxV3f5TdayMsGyQeyli/0TuqyQj2ddCwsNx3GIOAAAAMpy635GJSUkZbBs6kYTNEo1L5OWxeFa2pCwWz8xi8SOZLH7oCIsfOsyp/MAhVn7wEIsfPMyp/AD/hfgB4YfhftghcX/gEGA+vAMBAtIiPBIdejoCrPEjR1j5dwdZ/OAhKD9w0C9Pls/rJO8TVp0C8QzCtpXb/hj30CFGS0sVCJDpINvhA8Cst11nJLmB5HnevUEAULqhUgC4iBeI1w4VEIgTESYsVFay/kOW3/dayGv4fTha//uQcwnS9yCn3hWQW+8KyK7bBLLqNIaculdANv7WaQK5/LoJy67TBLJrN4Zc9BPXTMXJqdOYh2XXwrT14dSDvwEoj0sQGPVz1MtF2InovGMF7PhNt7Gcuo1Ydq3LeRlZtS+HTE54jXUQ9eJ1q3sF1ocJ4uEiTu3G0k+S"
    base64 .= "jI/h+Cva0ATbzLJqN2RZHVJZPPeoAGAAAB6owRa942hIAYBpmvl40gQo5EYBwLRQ/2MkRx4fRfu+g9zajSCTEMgh9SCbXAJZ5BLIJPU4ZfFfvBeEYdmkvowj7m0y46p8jhACmZc1g8T581qUJqOQZJD19c6fZ/l9b8D8mKirXxezPuLer7sZx74XbfLreySUDssgkNO4BYsfyxf1D/JFSoRwnW2SfN5oAqCN59EyFwA4k1ydURVQ2HEcCEVX9MwQwfzYpZAdawTZpBFk4W+sEWTJa02koQ7DeJxUGiOdDldpSAM4RAjLu/2HvMyABKiMpATjigooK7jnp3CYEF1WDv/FMlTZl0JmrBHz6y3qrCgz1pCTvtfprLbGGur8OPOvbA7xb74V9dd10/XkUiBUdwdJPmdWVFTU4QBgjPVB4y+pARgAgcFYJf4Nv6BdIP1NMKhrqUePXXMTZJKY3wkmIxUTeYcp4uGMd7pOY3QqaQjZSKojOQAaItNY0fC0YAdWkYSVwtipP/xFSBKjPA04ScjQAMNJQ5YVa8jkr/b34ytGu+hSPjiONm0N5d/s4dWw66bUgOdZUsAegJKkIXi2uLj4Kg6ARCJxo9QLFVVagdMFiN9onZM8H2n0QXb970EmqatHt89gTrozeOeJzmVZxA5TI0t2rgaOABQCAkfRhbXroFLxb9ssPAVjZ0ekS+Y38MtSzDYkE/fj5QXbgiDANpjSIcDsEBDEyD/ash2U79kv1X5k3yoJEIjjMtKlBChnjLVVALhJA8CReWg3MJKS7A84JAC6C2vf5QjHTlUij48gQyxqJqtO5SNJdJAgAQ5zVGrSaqAeNyTjWdkCAFH1tOsrmA/nZs/hzBB6GcsKl8EZJusi6qkAgu26NDD6hTTw8xAAsNtL4GjrDpD47pBgfqDODuZ7AgD8LEKSQSkkAE0wxjooFcABoI95OZhVOYl4LsQFyMgPXeHfBwt9GtT7BoP9TtSdrjtVxpd+yBi/"
    base64 .= "UwUzfDugBhxL6SesZhsASdrIQbp6HRwhtYRBqhhsME8x2meckEYmcwPxRRwpFWRbHcw/1r4rJA5nJhH7ss/F4RPJeO4XkgQmSQB4jLGOCgA3hyRAZRTqNHUvKxaFVmkzcEgzxvKuvRmOkFigs2THWB0mOlSLeLOzpNQIAoDHRVXB46CUOfGbxzhDo9tgtk8wv2zLVsiqh+lraZAqAAQAaNRL1MeMg6LcFQ+lglBlaEhyY5KDiUBep+6QyMoJMz/IYCd5XBIYBqHVTqkCsIGdAhIgEgDJOipE1lGoCEJXfjSPZdf/PmRp/W8ZblbnqlGtRo3qVJvxBgkAcHAQODtzdhAAihziEh0uwGRf1YIDNJvIGQqvY0PG1ZAhkYR0MvV+UB2JdIrxtgThefJZEB/5nVMgkYOnvZNZ+1Lko+HnM5zfozQISQCDh1ICYCPFzqApAbgIUaQSGokjdXxglJtp7Xj+Ysr5tevgMO9cwXzRUX4HukZYmGRnWjpZh/EZQQM+gks2f+4EgD3FxWHnnSpiuZ17MDT6eD34yFT1lBQAnjTuUH1xFeCrAZ/pVl0VaLCtEqRHO3ZH5odGvi/ataEnmG/ey+sAAAyjXg3M6kuAEJnMtsMsiREBGHSnnh+Gc/OQeBSkRhyOejHyA1Z+hAgOkLSqM0kdyG7SAhJFRcEFIEfduGqKx1n+LXdxi1+vNUjmC0NTSB0heYL++j4wvTPSSSmh/BUoOPPbdYZEZjavggVKQ7yLEW8wOZoc7UPiAPA8LEdIgMA00JFAUyBDea0sThMIEQVrkvo//6Y7ecN1J2jGBRmpmCw6UIl8Q13IjtezAGWlSwagkXn0xtvFqMIFoIj68QiMsRMPPSINUzWChYgWjFJMVKPfB4H2UxLAmNZlxi6FI6QhJwUCkUYafC3bQeLgYWHtB/vRZ3xwpHOH+p7rfM/DGwMo6jrcVqkCcFOgiwLAAO7J3NNAWw24CUWMipM8LrYyUVjIci5vAVmk"
    base64 .= "jtERwRFuilihY/kKmw+UAFiwc8X8XDPGAMCJp58zxL+jPZL5p/4+hGnm25LJNDRNMa6vDcbqdEoiCObrOnKpInR+XrM2kNh/QAA0PJD0aFcg4EynHrIfmS5+NSLCEsA/GS3uJQCwuK4cAJ7n3WJKAJ+RVSS1IGT72yQrgK7ko41whNTgS7TmSHYZdKhbFdPFCMRrbRDKOA1ZcA1AMYqvAMK5txYZAAhKLDwoge7cC7O5zhdr+0pEKyYbgJBSwK6rX0fBcL9dEgRSbagwXP3MvaoFxHfvDY58nywdry38IPPF6JcSwU+j7QYL7NIGYOXl5RoAtwVUgD06JLkXF0yD0Yirwsy4BgBOj87gOlaNUrOzAiNcAkB0rD/agpJAimc5rxbSQzGrPmTVaABl3+4OAsAgDsgVayGT1BQLRor5hl7nzFZlG4zEeyWtpB87Qviyb6ANauai8kHVl93kaij78ms38w3xb4JAiXtPMB+duBYe6IfSIQAaO281CygvL9ezAMsIFIyKtviFlEAmhx7oDIDEkV6Otvy7f8qE/hcdpBZ9AtLAus4UC0RcGhyRC0Nq/m+uzJn5oPWf17IzeCUlzh1AdGWfb2XZ9TCP2lI0S31uMl0D0B/JmrmWRMBVPj+OmZcKj0FW4++zsm07nKCUBqAU41qc4y/ns2R7wvO8BKVeQqFBaIAQ84MAkM8Rum0ALQEMRiYBQZXCrbjIBK+4mOU26whZssOFuA0yX3akAIHPBJYZuxQBwMW9YootMbDT1QhG8Z9/572+AWjUBz3jhzNZztWt4DCpIUe0z0RVLy1NDIYH/PQ6gLrnzJeLWT7jRb41ILtREyj7/AsX89H6VyJbjng16g3mJzwvkUggAOICBBRJSwANHN8o1P2Pv3IWgL8KAGIdgCkjkAOgEsbyeaU1+qtAfMTt3MU3f3B+HgKA0ZGBUYWiVQFALhULfx8AJoCUWMZpZtGQEQIARj24NDh7FnK79xFTUQk4uSSL"
    base64 .= "Cz1CPdnMNgBg1lkDVaoPrK8CgwAk5l8TMhtcBiWf/CvAfJS08ohXiKQ1jzaf5L6CADI/EadUgkCrgADjwyDwbYCABHAvBWvdnozJ1QMBunOvzhc6UIlIl/GmAYDXYn9dkQj31/ptZviMEhKgePnKAACk0mX5P/gxHMQNHq3jDXtE3mtRbwLTBoTZBh4WVA+CakFWvYaAxq/NfM1sN/Ok5BeOUhr3EglkerkkDgAZJgBgkucJqWLwoIJZAGCMDXQCIAnphQqnYWiRASB0hb/7kz//1x3t6jzVsWohSOh/iwFaGgRVCOZ5CWTWbAjl+7/jnc47W872ix5/ioPDYaxZFA5X5Yu6GAs8Zrg/i2CZpBbLqVMfSt//0Ge+3yfBER+8F9yXgx9FPTI8kUgg48sklaNCkJagBoBjoUjzzZcA5VoCVAMASUZ8MjBgmFjigryUfnx3zmdwYIQZo1wyUnWs7FzBACOdvpekQVUTctp0A6+0TOwAggDgmTEThAEqp6C29BBAUrpbW/cho1TVT9VD2h1BFUVqs6yaddmFNesCYj8gVQMWf3D0yuGvREDCo3zUlyUSiVLP85DwngNA2oLhfEReujxlBJaX+wBwqwAnJQGAaoytMuQ9wr/8SCY/1CnOzekOFFM3CQA9ZTJIjSxtWVtGYHBKJvLFaWb+j+7XBiC684uWMdT5YmtXWPm22NcMlvkELHoZT494mV4cC+Px9b7/EVKHZdaozS6sWB1gvlovidL7hhpQo19JAC72E4kEBwAHQSJRzu0AsRigAeCvBFoAkLMAHJB6HUAdCAm89sUg55xek8rY9g8TZ8DKtXr+r0aJ7ljFaC1Gg/4CBEJd+OI3ODLNEY3lnB6WxlU+ll3y+VaWWbcBO4KzDwUatV+g8w6DKyCpTEkj01gA4KDA/Qdc6ELAOcS+Ikvn469Y5w9Z/kLPIwCQ8SWe5yEhAFANxPUsIMB4NSPgawe63NA0MLQOEK5oNHHGY/zK06A7"
    base64 .= "NXiEfwDE0KX+dUMxx1edrMWwL/7tUW8SZ76eyxO4sIwbgJDIzoHcpq3F6iM/Z2cwOzBnV/mGjUB+rUn6GTMVJUVwhoNS5tzcN6TOl9PPYL+GR75mml7MkRqAO9T9OPJLEl7iXMLzzksgcAAoGzA08s3RLyk0C6ioqLA2g4xt3MrAoAEQDuOGokovRXDB7T8SMwA1spROl50tRrTBFEXKX41Wa+QLJvmHQfHYeGasAaDKYYk45PW+ngPCHKVawkhRb0qPILBMkBjhGoxGPuQSLnnOTJulmW+fqjb6xcUsJb6FAhDGHTIYGX0hkYgj408nEvGznucVS3+UDhIAjjwtvuAsILAXUFHhOBRqMq9KlDwu9oZ39iw7emV7uQHkd6IWseboNkalYpoGiDkyDZtB5SHAVQty2/fA56Gh8JePiFlHwFjEM4g+cLQNoaeC6oi6BIvJZJlO1cOXHvX5tPLM6Awh9tXOo60eFfMNZknGyeU8f51fSn/U+xcSiQRnfjweP4m/EgDcCIyUAA4eKl4zxro5VEA4gU3OBSBHQaYfurJtOyCbr7XLzlcd6zNTG3pKEigA6M42AIBxhf4NH7nCUXjivgfgTFq6mOvzMtRpXsUwn7k8XFMDLkHEAym1+eod5oeqSxGKeCT0V2EoYQr/NpiPfPwT6iNjlIcPcxjL+f7oR0pwPS+YfzYejxcmEol8IQVQBfA1ASEoJADEFFDr/xA/tA1Q7tsAYiUwwghMTg4wOAjd2dmvBfQ/jq6QDpUjMsAUBQ7DcFNpcMql9L4GAL9uANmXNTWe0gmOWEH1WSapy3Bt3mQkX6uv0QhyL70aclt1gryUa6Cg/0DIv+NHUHDvA3DigYfh+C8fheMP/x6O//r3cPJXj8Lx+x+EouH49lbJfPXMoWKAkARBo8+31hXP/QvBUEQALvyUJBKJc/F4vCgejx9PJBJ5iUSiKOHhVJAvCXMAqNGvzwg4xD+StAF8FeA+FKqOhoUycGRa"
    base64 .= "yTlAqf9P/PaPcgZgiH7FTJOkOFeMMgGgGGzqaa23Vb5aatTn++8iX7yurUewYHhdyPleSzjW53o4/uDDUDQsDc7NW8BKPvoYynbvgcSxY4D7FtgG0YKA07ML856vN9jtl32kR78NAL2GI3f2tDTgS/7lcvSfkozPSSQSufFEvAiNQlP8q7z1LMLBK3zMLwQA+zxANBnn/sPAiASB6BkKR7vjAhBuuSo9LEAgH6uST/r4++g2AEx/cR/cQdRP3nCG46iPcd0vQFcXcpu2hYJb74LCvz7Dzs17nZVu3c7iJ0+qwyA2j3m1+WhWhDpdkOhcEGcJxCaTudEkR79JfDCFLXSt+6XOV6Nfi3+Pz/fPJhIJHPlZnudlxePx/HgigUagBkBQ9xvXpgSSdQlNA0MrgTZzXfo9EJYkXC0AZWVDJj7Ny0VyULT7T86IA5XmiBejPhBXzhoslcH1NcEVPr7Kl12vMRzrdR2ceuzPcO7VuVC6bTvzzpwJc1gx16wvEh/LNia4U8l0oN1eJynDL0ABka3EvgQAl+y44YNiHnX/yUQ8np9IxI/H4/EzYkbg639/GzhkBIb3AuQ0MHQmUNgAYcQ4AWCDJAmhO//Oe/oEsBrZgdEr9ble7xdMlxa+OoatbQMm9HdN3wC7pAnkX3sTK3pmMCtetZrFM8W7AEznZDYf43ZM5YCduxBnmceK2fa9p9i7m/Nh/rosmPTWdzD45T3w+7TtbMriA2KqB+F2B8qxmR+UBr7eN0e/WPMv8YTxhyIfZwBn+VSQA8Of//uMD0sZWZauiwKAXgoOzAIuehoYTeiKRow1Dlr6Rp8BAPnwpLHrx49Ya0udZXGm15CPktVieR26s5O/f5wVL1oC8cxMaWko1kmGG/WIYnYi4UFOwQXYtOsEm/duFhv88h728+E7oO9jm6D5/evZJXesA3L9aiB9VwLpuQxI6hIgnRYBuWYJ27LnFM/DbnMEORivjD+p/4UqQP6jCJBz/8Q5"
    base64 .= "OQNQy784/cNfh/j3SYEuIAEMG0AvBbuNQJUg1AgrPAySgC0gn63Lv/v+EADMKaAy4hQgfMMOR3wtPtL56Z6Ua6BoyHBWunkzo+Vlmomu0S00eNCVlXtsf9Y5tnzjUTZyzl523+AtrPOvP4YGP1gH5LoVjPRexkjPpYz0Wg6k30og/VcycsMaIDcqWg38vs9yWLoxh+dpt9/ZN04VYDofAIKpAQCUJOLxMpzyJfC/MAzjqCV4/MCo958RNA6XhGwA+ZtkM6gyxiehwNlBXAC6UAK5zTtbj1cpo03bAIEwvpIn59bHWnWEoqefgZLPNvM8lasKw/NPlrB/flHA0l/fD/cO3sLaP/RPVnPgGkb6LGek5zLxe61k6k1rgdy8mpGbVjFyE/6q6zUQu2ktxG7COGuApC6F52aLM4YhYy+KNAAUg8RUDS1JLQZ88c9VgNTxOOpxIQgNQjHo8Q/HB98E9BlvgkBdOwaoCwDaCEx2DrBScqRFV/rlV/JNF7i4IkS6ZDg3/nIMAxBBgozPqdkQTvzwPriwdBmj585phppMl8uZAZdTUAIrN+Wxv8/8ll3/p0/YZXetA3LNSiA9loEY1csZuWGlYC4y++Y1PrPldUyFGQAgN68VAOmzAu78+yZZmvGuId0Hjn7xSTPGXKyRizeWFEjgJBCZzU/++PN9CQBp/Ckw+RSSMkguCeAbgUweCQtKAJuZeG88dpysoUZadGdfe93fATS2XwXxVTxuveMLHHKat4PTzw9h5bvFCEMXYLo1ytFI+3h7ARv68m7W/0+bWP073kXxLEZ3vxWM3IBMfEcwDxl54yrGSY9wxfzVLIZk+3OS0gGp3yro//hGVlaGT1cHwRjqhzDZjDFFtpgE+naAMAUkx8V/te3P/YT1ryQAX2TyQaX0f3BAi2sFgAr/PEBVACDIuQwcSYJZhX98yt8AMjZdcjgg+Dyd5fe5jp19+VXmnT7N03CdLg9x2kzPO1HCFq7PZr9O28Ga"
    base64 .= "3/8B46M6dQkj1yxnZMAqf2RLpqrroFiPYD6Pb6QLgAD9VjHSYwn7w4SvRD3tg6ahPgiREwTqkS9/MUhahvzAp+C29JdTf3EvF5J8EAhJECzT4iUHgOehEahVQBWeDVQHPSKY7wIMCEbm9RWvgPH1O4p6od+P33QrFK9cpVcL1Wi35+H5haVs/ruZ7N5Bn6NYZ6TXUkZ6L2fkupWM3GgyE5ktGc4ZKcW6ug6AISwJME4gngRGQDJgWK9l7OXVR0Sd7XYnodB0UEmBoPjWU0LJcZPhpodUATKdbw/I8hw80QCIXAcIJ+DkYnAlhCXECwpYdqOr+bIrP9snLfqC/jeyC2vf0SxWjDcNuQslCbZ6Ux57aOQ21vhuZPpywfgbVjEycK3BJDlSbSZLZsZQf6t4aAByAGAaDMM0GI4iXkmAYB6KTAlBrl/Bag9YxbbtLQqBIOlb1bQxaJOUAubysLE5EJwh+LZCcFopgKSf7Iqoh1ABxsOhyXcD7fuqE7qSDzeww3gcWu6TH23RFs7PX6C5rBlvuN2Hz7LBL+1mbX++npHeOCVbxsj10nAzRqpgsGKS6afIBEQYGMG4ChgKSL70CAFLAaHPUtbmZ+tZ4RkxHbX7K4k6CKwHCCNQ7RD6p4GUOuDPAUpAGIxX1yEwCb0fBIG5McV5HX0iyEhcVeYrpFnfEEB3evxU/rwdivxTT/wFvBMnuT/X8TyOP+Lf21LA7hv0BauJIh2NuGtXWCJ6lWa4+PVHbFB0R10bIl5LEBMIppj3xb6Ib4BESQtUISlL4Z5nv5CNqNqr51Qfmc/8m8/0SRLnAeU/aSIaqkEDwkwTKkuTwRc1DdSbQcF1AAfTI0RJUlKPgN1yN8u67ApWskocjOSM569fEeGoihZ+kMOufewTRq6RCzEDlFg2pmVSX/v6GO+lwcfFus0ce/RLSSHj2hJAxRf+aj3AB1ggDxlf2B5r+BRz2Bz+gGelS8Kcwv1pPP6t7AG1pRuUAMo+"
    base64 .= "MFSBqQJkftYurlWengXYEsC0AeyDoKEnhhWKgw3RhPZf4lQRO/GrR/FNoJr5vo4H9ub6bNbrdxsZ6btSMF91OP9dC7Gb39Eg8IGAv6skSVE9UDHqHSD95YqdDFP56bgBUPiM1YAwR3oIRFZd1NrADauB9F4Gq/91jDfO7qMQWf6BFzuZVr0+G+hLAfEr5IP8FYCR00BjVTAEAvMNIZiPfkOIaQRGMVSBIRBuNsRuLE6PiosZxP35snIfbC1gN/zpU2HF49TN6lzdyXwkChAI5vkAUH5KLcQGrmU1blkDrX62XoCAz9ulKJfxtAqRTDaZazLelA4CWLYNYALEXx+47LZ3AZeZAyAw+8fuoyD5ADD0OZcOAgiGOjAYrxiuniFUwElSlrQB8EhY8Fh48mlg9QmlgGC7GPv7s8/BA0O/YKTvckERjFejlzNp4DsgmKWYYITpaxTHa6Du7athx74iSPntx3yt3s6TA0DnvdbIw2S0tRIYAAMS1kepCMl8voS8lm8U9Xj4YygpwzewOUCQhDjDbOb7ZwZd9kCA+f6vsf0bATpjHUBvBhnnATBBOFG0ZEhO6BIesHEL9kODW98FkroMN1RkB0u9rkDAmSDn5ooZODL1iPUZzpmuaRUj162CNg9+xJG26cvjuL4vpoua6cYIDoz4IAg1ICww8vpoW8OSDmqVEX97LIVfpW0TsOeHQoP9ETUzkP0bBoAe2b4KkPeWrRAATCh/XgYHg3owxJgG+ieC5LuCky3zVpGUrv9izynW73cfMb4Wf71aU/cXYLg4V0zSIPB1tmaYa9TzX2kM9l7C7nlGrdEz9vdZ3zLSfYkvBdSIlmBQzFTMNsvipNcLTGCYoFNxMdwwVnGZufsiNnXJweRSwDE6/Y8/GAxWU0N+HTb8pHrQAEAma5siwhBURqD/lrAoFaASOcRIiIw4YnkU2JTFh1gt3GXrtcToTMXwVSzGjTW5xKpA4QCAGqkKACYTNAB6vMWGvvKN"
    base64 .= "ZD+w0vIE6/abjWJfwMzbBIE5krlel+VIqeNLDIPZFhC0FFFtQABcv4rVuHYVbNgppryhvkpGinm2eLd1Pg8T1/wMoIoTjB/OP2I30PmGEPsoUVLiaBPp0O3NOsf4Lty1K/mIF4abGo3yXjNCrdT5I83ZyTq9QUr09l7CFn2YrTsc3Rd7i6AG7vHzRSTHsq/S3QYTTbXgA8QEg6EeNDCMunFaA6TvCrjqh+9B3snS6oPAnhlIpssZgQ8AAwT+ffSBUJGvYyEosA7gEv/JJIHDD92ij44C6b3S2H1T5E/nQuRkvu1nMgRpLZ/2xQashK8OiI0ksx7D5+xBVSAZZ+l2XmYwP78swVQNgsD6AWeyDwY5E4ip/MXeBJCey+HmJz8DseyeZJEoqn8NaRB55k+CwLchBEiiZgEYLwQAlwoQ7/8xKmJkGJoKWuHonkEdnLrU6HATCG7mq1GkpIVmuhHORTM34BST1vLjWlf+5D04cx7fgO53NNoh8QRlPR/9BEjvFb66UUyUeSjVovL0VY4CYdBoNNWHiCMBgFNWbhAaKidlCXtqmnvn0EkBxgkA+Eaf/co46aeutUpwMV/5OY6FJz0SFqqU4Wf58wMacuI38L//xad6WpcrEJjMtka2iucbhnLergFhME6DZy2Qa1bAdY9v4sNMr8RJSYZu5/4iVuv6ldwIFRa7X6ZZhyAArPIkCLgkCK0jIPO1OgnaNLg93WMRm78uy5dO9uvcXf1rhKk3h4gtY6eo1xQ18v1y9CzA2A5m8vFw84shyTKyyQADjsDzF+Ks6X3vMzxj53dUcLTHBq4FsyNNJqilXgEAtb9vgkTZE9jJaGQuh0fG7XSuwqlTQ2MWfMdICp+CIoPCawR2PU3xb5RvAsBPg4tV/o6i2QZO/VewOtcvZzv2cxXl1M3JSFr2wbd+8BVDy+oXKkCmi+afAICxHayeDvYBIJBiJ6wKofv64GkWQ+QjqdEmda6/EKM6WHVu8F5LA0ME"
    base64 .= "m1LCtylWoaqBSW+L18D4dfHXw1EV4Mpk/8c3MJK62JGHGu2K2aZkMEe7CpP3eqagFoMMqWHXsc8y1u5n61nR2XKrnkFKsk7gzwKkyDd3/fyDOibf3DxU00DzPYGWEehK6PILEsgTQG9/mC327U2mypFmXvsjyweA38HRo1OvGWDH3riSkb7L4J3P8njhbv0nZyaZZ1i9G1cwct1ybo8oY1SvP8iyfKabdbPDFADUnoVx5oDnZTBf2T4pi9mPnt0iLMJkRqFJyA/PX8TRhp6W0AbTtVoxw4L5KSMQVxdZeblYBwi/H8Cl4/3HncJ6Rtwrcfvsi74B6I8csyPNERIERThcShGTWWbYgNVQ48aVsPtwcAbgInS4QEO6LQoZpIGZCS/fOgCi6+9aJ1gLgU0kUwWoWZCiboth2Kv7xNq4tXMYNfoFiT5W6iCkogOAcPn7G3oaANU6EVQFEse4GLv9b5vFtq7JQC32TSabTBDXATCo9QOzIwPAwCXgldD0vvcAD4eaAHB1plqdHPjUJgFQzSi7LgYTtVRyA0Ax3WyXuDZWN3X+a4DcsApI7+WwbMPRSgHrJmkPWINTXWtVIMPDg1XuBqIVanwvIDALEK9/Dyd0khRReI3uQmmCtcCTPHiYw2KaFrm2mAysFSjmq3BrJJnMR+qzHPo/8YngbBX24tEdPnqeNbxltTRSrXLUtR71PoOFuDdHv68OTHALUrMCP60+mXztctZg4Gq2J9PaOTT7PKL/1XIx8ijp/kwovS8hpATwysvLxTeDqvp0sHP+b/ih+/bIGVYDGzwAO1TOiRXjTEDwEWaJR6PzdUc6ACBmB3IZuccSeDR9mzSswnVyEbqX1xzhp3vF4pABADXKpSQypYAe0ZrpQv9rAASAo6aGqq1yxZIvf+PexVLW9Zf/ZOeKpeRS9Y6qv8M2E+9rFoCQZMQPP7JvngeQKkCfB3C8J1CKEiOxS5yYhO7tD3Ok+FeNdjFaSQIZFiCzE5X4"
    base64 .= "NECgJInIC0jKIpi4cF9wJFVCSlXd+cznxmKVVb6unymxFDiV6BcSwWeyao8PYjOMP2HEHy+TZXVfxH46eAuvC5+pqL52gUFfh3ggF4BUGiMsgl9yGhhQAaGVQCTzIGFVCN3zL+0WZ/QN/eeLc5/UCNf3itEhxtvqQAFqJSMDVjLSawms+VTq02rWNbvgArv09rWA6srclVRlKing10tZ/2v93UKrroKCbdRt4/64GCXrj2sS3RfDyDl7JAaM7WMn86OosnCVh4inVEDVPhvnKtwh/tWouuvZzXzOKzrGGtlmR6gFHpu5Vqf6EkLd6/jcoMI9gN2HxXP/ofq66m4QurnrMvFpXy5RTEYpcW+Kdb7WL4FgnkMMMtlsox1m9oc8usaNwqUho9BlxIYpefuiSBiBxjqAcxpokmJ4ks5FV1qWYC1/jiuAq8Ac9cqaN0c87xDNbLwXx74D4tboMH80qjzXAJZz1b3r4Gwx7gFUXQUoUqC9b+gWvmYfBK26tiSBrLdZT7utARBY0s6/ljYMqoN+K6DBwFXs28Nng+2I7O8Ixtt2gnMA+EvB/pEwxvj3AvxpoEzo2hmMIHQ4Emtgo2/ERpri1ES+JAxXAAgs95pSQHVq0E+PzD5LWf8nNoiFFXMGEACrqxOC9c4vLIUr7n4Pt659xnER7WBmAAQmMGQa/msZtUa7/XYoW0Cm6b2UdXzwA3b6vDGdtftftikoHRSv/JXPSJLplRFYdQlgkwNZyISlG/NAiH+/oW7xZwJBikndmSYwzLTBzub5pi5ij4zhH16oZH09+ajA9Is+ysU9BbGVy5mvAGCSVb5ithnHuhfgl+8VMAEU6gexpH3Pc/YzBuH6VoscoAjZAAnmej9A1QtWK4BDX9sP/OUKpoi0R0mAVurRrzo0oPMDAFAdynUxjh6cArKMN/f7I6YqksshVlX9f5m2naFRxusVGM0SDIGRbdJqYdjJ+hsGpdwa9gHgt8uPr/PBqW2PZfD8"
    base64 .= "bPGZ+Eq3j13tDPhh+yw++m8ICcwCwgCoBqkO/OFznwHphSeA+K6YMQe2ma862Hzcy9zhs8nw5+lWAy4Bk5SF7INtBRoAWjS6wOvy4yT80Z0oKmFX3f0OkL6rhHgegItZJvNdIl7aI2Z9zTQ4UxmA+cl623F1Hvi7RrSr93JYvjHPAPZ/gvz2hyWA/YYQxyipjNANn7MPSKfFQFKW8AUa/i4dtLBTF0ta5FMPpMUinh9X3qO/imPGR3qb4dyfdFrIrn1iAyspS4TW1MOUrA1+GLp3Pi9AfQyk29tYP1FvLDcF75HMuqj6YZylst4qniSsKyflJ9vG+wHzt9u+BEiL1+GxceJkMa+bc6S72uTyM/3FwpEEQPjz8U4JoAoyfx2F405gPEFh4fpMGDd/N4x7Yw/LeGMvZLyxF3/ZuAV7BJnXC0Qc4b+HZRj+NqW/vpuNe303y3hjD6TP3w2zl3/His45rH9H3UKUJA66jbsKWMaCvSzjzX1s3AJZXyx/AZJZd9GedH6v2iXqib8ZSKp9KmzBHuwTUGkz3tgHSNh+3s75e+CFxfugoLDEVwFRizuudth+9r0vAXwABA+FOhhuZWAvMSoyH/T8n3GGjgzUN1xnHeZoj0lqS/v/B2fXLdAOsz2VtEmFW0vBAQA4loKNhI51ZUW+v41MNyPE6qJxXRm5xJ+mcP5+OkeYy68qYVWJY4dhvU2y48u6I+Cq1A86X7uf1bUjbgTJdYCADRA8ERRqjKPhLr+qkEqnjjJdVD5+mtAGlbxOahBGkV0ffm3fO64DeTj8AuGOOiajyHIc/nb9nWGOWYD/4UjGV4gCqDUy5J0dVUAlFLmRFOVfXVL52Exy5V9VP1dYRLxIZkbEd1KgHEd4JFWjDNd5gNAswEHmEfFIZkYw2uWnydXQZPGjyE4TxXwXsyLiOUnGDalEZx7o5/IPUkBaOfOphKx0obpZVPk0sDoUqLD9lmxHYy6qgQ6/6oRXm4J1dAKmuu1w"
    base64 .= "xMd8Q3m7yEzryCcpOeJzXgsABKeBziNhlYx4k/jminv1KmxaO97qic7Pyx0e4eRBy6Bz1KNykm1VjHE5ES+YTrpQHWwGR7UrVA9HnZJSVeJIctkAEe8IisjY8otyKhwAIO9EMbz/r0x4f3M2rP/XYSgtjcPWb/NhyfvfwZIPDsCidXuhoLCYdxB2WiJB+coc+h0vLFa/IImdOHWB+xUUFmM6yD9ZDPnilx07cZ6Hq4cv1K5fdR3WYdmHB9jLi7+El5d9Ay8t+RoKTp4PLNEqhsYTHtvyVR68tW4fvPHOXtiwNQfOnC+z1vVFPRa8sw9+8cx6+NXwj+DBv66FVR8d4P5mn4rZkqPvq0JWOhuEIRWQdCGoEkKXd7IYRs/+Au556j247S/r4a/jN8I3BwtF0+XLouet3g2k5UQgXWcC6ZQBuXmn4YHBHwBpNh5I1xlAWo2HDzZniv5ijB3MPg3fv+N1uPzmOdDk1rnQ+BakOdD41rnQ5Pb50OS2eXD5LXMkzdV02S1zodENr0LKzxfChRJ+Bp//vrT0G5iy8GuY+tZXSGzqwq/YlIVfMXEv/PEeadKcrezI0TMcQFfcMhtIy/FAOk4F0m4SbPnKX6JVUmzhuv3Q7We4mjcLSOdpQDpNBtJ9BjS/Yx6kv7oNH8Pz0zDGfp/2IZCmE4B0mQ7kyrEwbOZm7m8zyqRkYTbDQ2SFy2kgVqaSAyF2xuGRD9t2F0DTO+YDaTMJG085M9tNgkv6zYbVGw4q0QxvrtsLpNMUIL1mQI1+MyH32Bn225EfiQ7rOwtIjxmwYVuOlo97DhUC6T0TSI8XgPSaCSRlOpDOU0SndZkGpCvS9CDxsOlA2k6Gxje/qAFQUHgeSL8XgbSbDKTTVEo6TqWkw2RKOk7BeyAdJonrjlMor2PTDFj+0SFejzY/msfrRvrMBNJrGmzfnS8QLaXKmNe+ANIGQTwdSN/ZQLphvaYC6fsikB7TgbSeAPc/+x5X97Jp8NSk"
    base64 .= "T4F0nExjfWdS0mEipM/ZysNCjDPJ0i94jX4h/tg8c5BSAeaDIUEJYE8BHZliFYrOlEKLu+ZyJsb6vURJ58mUdJ5EY9fOpqTLVLi0/0woKLzAmbBw3R4gHcYD6TUdal4zHY7mn4FHRn2IoKCkzwxKuk+hG7Zl6zbuPXSS1bxmFpCe02ms1zR62c0vQfv7FkDbH8/j1O4n86HdvQug3b2vG4R+r0Obu+bATX9YCiWlAgAnikqg5nUv8ZEZu+ZFGuszU3R+FwmE1Ok01ucFWuOaWZT0mkFJ8/Gw/OPDvC7t71sIpNsUSnpOo6TnFLp9t3gRFLpPduQKUGL63jMo6TqFdnvgbej5qyVAuk9GsFPSdxYlrSfCtIW79GB4cvwGBJ0X6/uiR9pPoOmviS3gQN9L0qjBB12zc6Bs55dQumMXS+Tmqvz0K3UjSX3ASpJhBGoJYB0ICWdg+6EbP28bkFYZEOv7AiUpM+D6R5fA9Y8uBbyO9ZrmkTYT6YQFXwoAvLsbSPsMSlKn0Zp9ptKjBWcFADpMoKT3DI90m+p9vFU8QIluz6ETrGbfF4D0fMEj7SfSpyZ9AokEhZLSOJSWBamkNM5KywSVlSe4H/5y4xMYnD1fBr8b+R70fGgxkNQZCELOsFsfXwa/eG4tXHnHfEpSX/BiPWfQy295FX76XysAGY3vXG7/47lAuk72SM/pHkmdTHf4AICf/HU1IIBiyOSOE+jvR6wDfAM8ho18aTOQzlNprPdMj3SaQNve/QotLUsIAGR8hOm8Gn1meaTdeC/9Vf60UKB/VSGJ7Fx2evgIyE/tC5mXfA8Ok3pwiFwC2Q2vgIKBt8KFteuqBgKDQjZA+AURyUkWCD0fegtI50lAuoynre96GZ+Dh/I4haa3zAJkKOk0mQ743WLe6LdQArQfT0mPKbRW78k0r+AcPDryA0raT/AEAKZ4H39hAuAkAoByALQbT5+etFEjvqrOqjPMWfEVkDbplPSc4ZGUKfSb"
    base64 .= "A8d5nrc+vpySTlM90mUy7fvwIlUOB1K7e16lvC2YpsckBQA4d74Urr5tNqDkQulQt990mpV3WtcPmX3lba9QbBdJne7V6PMC3XekUALgYyDtJ3mxPi94pG2Gl/5aEAAqk7PTZ7Lsy5Hp4r3Kh0kdOEjqig9fkzr624Xn5FdKI88PuGwA0Sn6PICQAHIpOLTix/cC/Ht0R46egTr9XqAkdQolbdPp42M+0I3/9ZB1gEwjXSfS7w/klYN3Nx0E0jaDkh5TaS0lAYa9BwIAMz3SZZK3YWuWzgMlQC1UDanTPdJ6LB00gz/+XW1n1nnWol2iDqlTKek2kW75mj9PCDf/cQXqfo90mUgR1ApoOFNpe88cCYDpHuk+0du1VwAg7/h5aND/RUq6T6KkywTa/M5XaElZXNZR8KPXgwuAdJoo2tB1HN3yFbdx4L8nbMB6eLFe0zkAxhkqQDWy8Ikn5YcpxUc2EATZ+MW1mg3lZ+/wM3j40m38sGVdKNu9N9Bem+kmGQDQEkAuBUdJgJDxx9ZvzgLSaTwlvabgKIbpb3FRzxueMX8HkLbjKEmdDLX6ToO5K76EZ6dsBNJ5IsWRV6vXZMptgOHvC6nQaxolncdTEwB7D5+Emn2mocTwYp3H0+t+8xakvfIFDJ+1CYbP3ATDZ/0Lhs38FIbN3ATDZmxkQ2dshCGSBk/byOOdOFWs1yXQvbiYAwBQlJMuGXTzl0KPDkQAdJzIAZD64Bs4a+X+QgK8RkmXiR5JncYBsOXLHC7mC04WQ+MbXwIEOYLp0gEv0cLTpQo8gN8hanHnq4DgICkTaCwlA76VEufJ8R8BaTOWcgC0Safpr34uACBnFacGjWAHOJPVF9YIHLvrR1D2ySbwDh6EwvRJcLAmfhZPhCMgzkyYokGUjPlIahagnwxSAGDMBEB0Jujm47SubTqN9ZxMSfux8Mbar3XjX1v+JZC2YyHWayrEek4C0j4dSKdxNNZzEiUpk2jNnhNpbv4Z"
    base64 .= "eHTEegGUHpMphksA8IbsO3QSavWZChi/Rq+plHSdREmbsUDajOGdZxDeA2mL/mOAtB4NpEUakA7jYF/mKZ6X2uKd+fZOVAHAy+ucQT/dKUbkwMeWUtJhvEc6T/R6PLDAAsCrHACxntO8WMoEr+Vts6D9wBfgpcU74JbfLeTlxNBAbD+WTpy7WffB/FVfAemQTmM9JvC2tbzzFbhQyiUE/Ne4f3JVFEOp0iqNpr/ymaggvlx746dy5NfhX1ZD5p689wHdL7w9+ExD6y5wmH/StgGPU/iM+GStzSsXhWwAxtj1vhEYwXgDVbwz39qBnU1jqRMpaTuSLnn/W93411d/BaTtaMCwGqkTKOk+kZLuE2isx0SPdM+gNVPHowRgj454H0HEdSsHwBeZuqHf7M9nCCLSIo2S1v+gpNUoIK1GAmmdBthppOUoSlqPEvdIbUbLsJFAmo0A0mYk7DnER5yu86xFWOcxqAI80mks/XQHn3XAwD8sBtIhwyMdM7yUn8+zAPAKSievRuqERA2sf+cMSq4cQae8sRUWvvMtkOZjeDtj3RHgk+GhQevgN0PWQu1eOM9PF/3TdDiMmMWfX+T1eTLjQyCt071Y6mSPtBxJx778L+6Pxeb3v0UCoAH/fM7Rpq3AKxOzGR6FMShZsYpl12sEh0g9Ho9/sHrWyxcDAL0SaAAgnMAmdDPe3I4d7sV6TPBI2zS6+P3dCqEwD9HfJk10TEoGbXjNRFq/L3bSeMoB0GMcPZp/mj0yfB1KCtERndIVAHgeZ86VQtrLn3FxP/KlT3kHDp/5CYyYtYlfC8Jref+ivJ75CQyb/jGMnLkBzhWLlThV55cQAAieHljeWPrpTgGAWx5bgiPZI53GeSn3zxGzBwmA9ve8AgIAk7waqRM90uYflDR6hg6ZIY6j93/4DSBXD0W1AiR1Cm83B2HKBMC2kquGQP9fzsM1CT2In0z/AEir0R4fEC1GaAlQunkL/1A1ivZM/snb2pDT"
    base64 .= "tjucfHYoFPzxSThx/0OQm9pPfHvBYH7Ola0gUXCco9bmlYvkNBDPn7cPqoDKACDnqOhmL94OpNUoL9ZzsocjdO5K3wZ4YSFOD/9BSbdxtHav8XTPwePwytKdQFqP4n41e6TT3GOn2SPD3pUAmOSRjmO9DV8c4VOvE6fOw6kzJeAlEjh/Nd6JI9+tb7wZk98nJOF9Qr46hVJ2sqiYFZ0p0XV+EQHQ8h+UdEdxP4ZukhLgtieWU9JuDILQS/nZPJ5eACAB7X/4GpCO6ZxZsR4Z9O7H34RfPfk2rPhwP29v4ekL8ODfVgHpiKpnpJBMLUZQ0mI4kM5j4FfProTT5/xXxXEAjHsfQSIGDwLg5U95Xqf+9rz4PJ7xdfNMbvkT+M74Wjn+ii+iE8jr2QfKd4q+D/ErgqQEQES2VQDob84CBLMdqsAAwNIPvmOk3VgaSxnvYcOlIcNp8PRPgTQfQUmn0bTJgOmYAJZ+sAcBQ0nXdASAWAhCALQZ7ZGUCR7pkEa3fXMUDmcVQuNrJ0HjAdOhyYApgm6YTAVNoY1vmAKCJkOTAVOhyYBp8h6vxT2nG6fBpT3HwU+eXKaAyWYv2gacOSkTEqT9KO/THULl3PbYQkrajfVIx3Feyn1clHIqL/eg/d0vAoKTpEz0SNexdN+hEzo/1RcYd/eBApj++mZ4etx6eGbSRpg8dzPs2nNMhes+RPdU+ntAWo2gCCjSbBBNe1FIk7wBt4uPa2nmC/0urH78Smp9yLzsKsjr3hsKHn4Ezi1eKt59g/kn2xG1ZnQSACWstLQlB0B5eXkn1AkyIJwwvATMdu7JZ8hMHNGk5Qh6/3+L+T7SHY8vAi4q246iqfe+xAGARiLGI13G+AAY+g7vCNItgwNg+7d5sO/wSSDtRgPpkAakUxqQjvj7D0o6pQnqPAZIx1FAOowC0mkMH2WYJ+mMYWmUdBkLpNNoIJ3RfhgJ1/96Plfp8YQHsxZ+AaTZEARhgrQb6f1z80GI"
    base64 .= "xz24+ZHXKWmb5pEOo70Od06Dr/Yfh892ZUPhqXPQ8e5ZgJKBS40uo+m2r/nMIdAfxRfKUdrA2fOlcPpsCRQX69lAYHcUV+PQPYkAaDaUkm7plFz5LCx4Fw1ogNz2KXAEVQD/PG5dyLm8OZxfthIufLwRv5kIZd9+C/H8fKWiBLBwsSjvmPXx6iTkA+BERUXFZcoIbEQpPR4CQAShK75QxprdOhNIxzGcMY16p9MDWadg194CqJsyFnC0kGbD6BNp7/LKvr5qF5DmQynpPJrWTBkjAbAWSMvhoiPaj6Lbvz0K+w8VAGn1PJAOI4F0GgGky2iIdc+gsW5jvVi30TTWPR1I51GCOg4D0nUM1EgZR2t0H+fFuo+hpMsonoZTs+fgnj+/zbLzTrP2d74AV1w/mYMl1jUN86NNb54Obe+YAfX6TKGxLmO8WLd0NPYo6ZIO9XuOguyjp6D7fXMpaZ/mka6jKen8D7r9m6MBAKB7ZekuqNtuOFzSdyLUSUmHDrdNgAsXzM/IBPvuiZFrgTR+GkjbwXD/0yugpNwDeuE85DZrz+f9aP3jp+5zvteGG31qYKlrJXfg9Bk49pOfssLho/2ynJLb2CPwAfB1RUVFjAMAHVC6TQHAXAiKOl2C5f8pbR2QKwfTGinjPNJlnHdZv/G00TUTKOmcTkmXf1DSZjjIqZYEwGDeiTW7/QONQAMAYyhpO4J+svUI4Pf4tuzKYlu/yoEdu3Phn58dAp5nx9Ee6TiKXn5tOmz44jDs3JMHO3fnwv1PLeFSBAFAWg2lvx20DHCxZts3ubBlVxZkHj0N3+w/BqTtUCDtRwIHUTcEQBolHUZR0m6kqCvWAUHbZTSvd8O+GZCddxq6/Xg2oLQgXcZ4pPMouv2boARAN+ONL4BcNYyrPNJ6GG0+cAoUGwaoItxAQmn03ZGT8OGn38GOb/zNL3zGP6tTLziCn7yPoQFYH47EakPJR2IFVO49KiCwkvX/hMwOXbl6KN2q"
    base64 .= "XpDhlxXimw8MfEMorvm8rZnPAQAwkwOgigdAsCKHsguhQeo4StqkeTEEQceRlHQcQUn3dEq+/yz88An+cSheufkrdgBpPkgAoPsoCYA1QFoMpaRrGiVth9ENW8QGjOH4bKBh33GUdEzzSPsRtNWtk3Se+PvU2PeBNB1CY11He6TpIDp8pnxY1HDbv84GcvWzQJoORhACaT6EkuaDxHWLoUBaDgbSegQl7UYA6TgcancbA91+/DKXUp3vng5oL3AAdBxBt30d/F4wullvbQfSfDiNdR3rYTs63D1T1cFuj3KhcLw48dBvpRGIAEApUAty23eFkg2fgHf2HCQKC6Hkw4/g5C9+DYdITW4YZnfvB/wrZa5lYBcffQnweAAAnufdJZGh1UAIRRZhvdds+A4uTUkH8r2/IYOBtBgC5HtPQ78HXuOHN1QD52kAjKI1u48EBMCjQ1YDaTkESLfRCADYsEVswRr5s/2HT0KtlLE8HWkzlKb+9BX83q7uwD+nvQuk2WAuwhEAz0/5Jy9T5YEj7mThOTZ36Q6Yt2wnzFu+E+bi77Kd8PrKXbBw7dewbP1ueHfjd/DxlkMMdfyh7FPsXHEZu3ChDNrfORMBIKREp+F0+zcOACzcKurQDeOMoldclw6z394K81d+ycuas3QHm7NsB8xFWrpD389ZthNeWbiFbdklXnJdsuET/HoqX+tHNSAWgmrAIVIbcq9uAzlXtIADpIY2DDHswnsf+PVxMVyRDKsQhn55aWlp6wAAKioq6lFKsxEElUsAFS6+jHEg8yQbMWU93P9fb8Ev/74CXnl7K86hdcXQzVuxHUizZ4F0HgE1uw2Ho8eK2CODVwrAdBsDpO0Q+Pjz4Dv20W3elQOkA9oCOL0aBPc8/qYAlVw2/RPq06aDhAS4+jn63OT1AQCgdRzhko1Q7rANHe5+CVUA2haUdBoK26UEMI+MTZ//LyBXPsMBwFULgrXZc0CaPi+oGf7i/TNAmqIkQnpO"
    base64 .= "+Nf7M/x+yHJd5ok//5VP8XD0HyYN5ILQJXCI1OF2Ac4GcORnNvk+FK9YbbU1aO2H+SbXAADWB5ivHACM0XaAzsDKyJFxlDPDX1u6DcjlfwXSCsXtM5CbVwQPP78cO04wuMVz8NFn4uNSZroFq78EctWzXDSTJk/B3zPe4Y1WFvVjw1YD+d6zIo/GT8OzE+T2qKvuVSFjqltenoDWt78gpBTm32YQbP1S7FeYdXx3wz4gVzwNpPUwDmTSZrBBeC/9Wg8S1AZpMDcCyWVPwhMjV/F8FCKL0tIBdwFxvo8jXe368Q2hK66GE3/6C4tnqlfj42tlsJ3RbVWSHKW7HOA/s3nPHWOsGc4PeSSeKJhpaJdQdpgaDVGnXNEtff9r1u6GidD+tqnQ6QdTIP/4GfjD0FVQr80gqJ86Eup3HQ6btgY/xYpu8OT3oU7LQVCvx2io0/rvsOZD8VEIFf63ceugYYdhcFmfNGjUfhCMmik+G2PXoVIyLWWZN0qAHj+eBfW7j4KGvUdDwx7DtOGm4oktWGCjZm2ALne8AG1unQJtb50E7W6fwtrdjteToe1tk6HdbVOgzS0Toe2tE/l929smM/xtfV0GpL0kvnTC8+NXjMWP5rHzb74JRUNHQOGzg6EofTxcWLUaEsdPyBjRbXSqbl/376uoqKhl8147mqAjw1LgIshIKw55enhYg5WVxRkusKA7caoYsnJPsZy8IpZz7DTvcDMP7Nxjx8+yQ1mF7EjOKU6YjwYcAJw5VwLHjp+F/BOCzheXyQOVbjDa5OwsIyz/xDmGxmBegSBsgx1PaRKsGy75luIBFYNKSoUf/qprPyzOD5TihpXOEw/GajYHHfrzOFVZ+DF54I/+n9o8D7iKioo6lNKDIVugKmBIEsc+Bs79bGe8JcvUsVakQONdzi773yHbJXsUvRKTIomTzwfydkX3YZBsSZz8PKDU/WttfjsdPiyKo09Jgn+LklTKD3fE4Q1yxK8qXUxaS2pF"
    base64 .= "5SWY5ahz0nTu+P82RdTDJMl8/IBRM5vXkY5S+ldMGNgfsBtoViLJE8SVkZ8umcSx7yuhKACE8q0kvhnmkoguALvKcKV1EZaVLJyTKruS/KTel9L8BzaPK3UAMEWBINIeiPR3+FWHdL4RHRdgQFRaB7nC+Ht3Hf7J0kWVb99fBOlBZvbhRfSnYj6l9Ambt1V2ADDDQJHM/CIaWVnH2OF4b/tFxbPj2P5RzApQUOU4pVnS9FWgi2DiRZEx8hOJxF9tnlbbUcaGB0DwbzQk0LE2k6Ou7TSu6wBF+VdCdn2iKFkcO8y+j/KrLgWkQzA/5BNjUEYp/bXNy4t2zGM/w6fAFBDsQp1UlTg2OdIgaFwqqNqzlIuJy8u3yrEHgDM/l59PKOZDUsaZj4Mi4ine4Fd7GGPX2jz8tx1j7Cpc1FMzBA4ER0WiCSsePGIeIqNxLqYnJxE/8EUuM98k+TnTVJOC9ZV1ccSrnKLraZOa36MDgAsAMB6X9W3e/UcdY+waxthbIFcNTYfHyrBS+HlyTvKaRpAzLHg0TeSBfsI/mN7h5yJVH9vfIl1msrRVyCdExiablY+uv2hrMJ1gspEHGuS2A4B8/BpOWVmZOOP3P+XwTBml9GkKdD2llD9LZVfuf91/3gGlxQDwLQDMY4w9UFFRcbnNm/9xh6eKGGPd8EFTz/N+7HneA4yx+5nn/czzvJ/jvUmU0gcppb8wfn/BGPs5Y9zWwHDuh2TEfxDzwnxVWiPPnzMmrpnH7sd8KioqeBozLZKRlterwohj5mmVwdOqMKwrpXFedxUXyzPzZCL9QyofVR+sm2wH/5VxfqnK52lFH+D9Q7h5I+nHjLH+jLHmdv9frPs/XL9WCNKfVx4AAAAASUVORK5CYIKJUE5HDQoaCgAAAA1JSERSAAABAAAAAQAIBgAAAFxyqGYAAAABc1JHQgCuzhzpAAAABGdBTUEAALGPC/xhBQAAAAlwSFlzAAAOwwAADsMBx2+oZAAA"
    base64 .= "/jNJREFUeF7svQe8XkW1Nr7PQWoAsYtXpLf0QpMi2MB77YCoiF2x4rXS4VJSSCEkdBAVqSEkofcmoIhIUXpJL5BGGoHkvO+eyf+36qxZe94D9+vf978nv8nee/a0vWY9z1pT9n6r6r/+/uvvv+Nv3bp1XT74NP/1919///X3/+CfB/7/qwTw/+pz/dfff/39199//f2v/3sr1iLG+N6enjiw3W5/st1uf7Gu66+tW7fuyDrGH9d1/cMY44/qGH8aY/xJXddH1XX97xhaeITrn8F1jFHu/aKu65/z+S8hRDqHOAiYns4jHOEaQ0z3oDwpQ+5LGVC+lPsrCCYdxMN9bleL2prCz2PUdvgA5Uj+n8cY/53bTfXF+AuMixHqgTibHgLEizyy54gpDdQDaSSdPM8vIsss5vflmeUI9Ul74Txrs5MP3IPzTMaufbavrCw4f/TPZcuHcyyHn++XMcZfxjpCvRKwnyBPq9WCZ8z6E+TZqlu/qFstyhvjr+Ao8jbtkyPnw7ygj0fWdf3N2I6fizHu8ca6dR+KMW7odfz/l38l4INwYoy713X94xDCpXUIj9d1/Wpd13Hdf/3919//5X8hhNdCXU8PIdwWYzgtxvivMcYtLQb+f/e3bt26t7Xb7Y/FGM+MMT7vhQZ/McZ1MYR1QATtdjvWdRuPoa5DXdehzccstOsA9yl94b4JoW6baz6nfBradGymMwHq4nQcqJ3chli3qf2hrrXtWH+AJuT1cRu4fel59D6kb+aJ7XZ+rWkk3uTBdrVzGUEdtm3SZv/Mti16vy3PI/fb+gwoHy5Pnq9t7vG1trGNssN2l2STniern2Xt+5zbhWUauehzggywrdAGbHejPugzk0+vQwh8nuSM/Wnrp3RerfGvrutlIYRbYl3/cM2aNdt4fPw/+xdj3D7GeHwI4WkrEBAUd6ZVxKwzWDG0k6FTEVgkee7ERkdqeUEVry0djkoLCqlK6YFkFQ2BYBTbKijnY3CZ"
    base64 .= "fKSYVgEtiEE56cjnhfo1XyHOKH7vwacp5EPSsrIz9y1IG3myOJIVypNAnPoype0gv6xNfN+SKcuHgyU9lSOXz/3alLPTIW1LTQDP5OLOBfydZCH5RS9Vnu65Ia3V/bquXwshXBNj/JTHy/+1fwU3f/cQwuUxhNflwcHCq+VxAss6wAk6dYJVoGYH5QrGHeBIQpXLpM3yaVxStNza2843FqMQMJ8lA4mTZ3ZtkHRqdTi/l0ejTis/Uf7CMxXj/nsCgDLVVSRyeK5Ge0Xm3P9W/tqXcm37HIMBefJamvkR+OkeWHBNI+m9PJwcs3a7e6UgdVu9bLY/J4MQwmMxxu+te3Td+hY//9f+xRh3DiFcAQLXhzQP33CrIFih2k4rxGl8QWkkrV7TsaGQjTJYkTK3mu958KdnadTTe8gspyGA0rO9xWDrt0pHwGy2vVQ+PXfn9nvZ2vheywoc50i7Ub5YeRvv0gmRqkfgyqAg/ZXyqtuusjbl22eR9E4vUr2pHv/MqstOVlbPU8jKAj/WEsETdV1/2ePp/5q/Rx99dP0Y40khhNXwQGDt2SoUBJE6oXQ/6zQ5N/c7KXcpZJ3iFdCUbzu+FDxI/DUEfQ7fbrHuhTy+DbZcmweU2ZKUl1mxTBPUAlq5lmRp8/J51ib7bAUSaJTRQVbFUEpXiisFTCchxUv7vL5k7e7wLCp/Q2x4LLXJx/nrRtD7OAwVIogh3hFjHOrx9X/037rWun1DCI/IQ9BD4Tg7E0ZHRVAhwznFNTrIHjkgYErpfDDxXhGy+53ym3sIGJvOKIR/3ka9pgxfrqYrWGQhSXJ5O7et47WL76jEvm2lvCadb2cp+Lq0fCAkG9+hLIi3xOplVyJWT6Q2XspSYpD2cXqML/RBI5h8kkfPXX8H9obyAPekTiJn8QhijD0hhNHr1q3b1GPt/7i/uq5hgg9bTsJMs7ki8I5gfjMhl/L581KwdfBR2+Hz2o43oQQEr8y+jF6VRtKYa19n"
    base64 .= "FtehLBlzW6XzaYpxPt48NwQEtK/Ly5HT2PF0pvzspcB5es5yvVkwbbH1FGUk9wtts+UpAKVthTQ2rZRnn03TFdonZVqgZ/0P80NZ2/jckEFJX4DgxZCGEJ5qtVq7ecz9H/G3bt26t7fb7avU6sPsr3UzS+D3oSCAxn0pyw0XPHN3PDdlZQpm0mK5orxy37bBdVaj40QZSvVyiC7etl/a1RiidKgrO7d1+vo7nRfK7ggoV2ZD7iYdtF/uKzGU6jfnKHu+LvbPW9EjH0w7FNyufpW5iYNjr/K2cUoA5edKMhJZcH2FZy3UgZOpTAKr67r+qsff/9a/GGPfEMKT7O6T5ZeHKrlPXjD5wzbvF9JEd62A8+X4+n15/lpc0VJZ5lwIQY6ilI02+HrMfSsfn08UwlthW1cGBARcoc7SuQm2/aV0lgikvW8pXQeg2TzFYNJo20pW2Ofj+rwcfVrtt8LwQdKWwJg9e+G+hCTHVE8pXZ6fXX4IZtibeUt01FnCEMJwj8P/LX+tVmv3GMIiBn/qdNNwiRO2U+EXhOI7kISSu8INZYU43ZiR55UyPVgwXu67eiWttlvS2Pz2Ga2CmGfEeDm6tjXklJWdyy3L766zcn1ZJpS8CQneu8H0vZSbybJDGk9ckkfkJKD2APH9X7wn1y4d6pUnAZGXicvKMedez2zZmtecZ3Lw6W3ZPkibpExtgyuHy9B0nMaQwOR169at5zH5v+yv1Wp9JITwqoDfP5h/aBRYb0Lhe0oOvaXtdG3OoT7vKfg6vAWUeLkWhbUEoITiOsjXIc/QK9izY6pP0pC8jNvIY0m4topuFV/Jxw1jMK7UVt+uknIWQqb8vaVzMlJ5SN5SGdZCe/lbIDoZlPJiG0z9tg689xY9DC3bew+SRw2bKZvjs/o7le9l4s81jo5MAlNhV63H5v/0v1artV+McSU0wrOuCPRNH7oU5+4rYdjye8vXSXiFcuy1VxB77e/ZPLZ9eF1I5+Xj70tZ"
    base64 .= "oDy2DN2d1ku5xTKtArr72mZDTB3LKV0X6i6el+Th05TK52C9RTy6sotl2XhblrTDlOXrI1A1ybwI9NLRnGsZcC1xBQ+1VJ+ETs+lcwe42ZFIoA715Pvuu+9/HQnEGAeGEJZ78Gcd5AVkHgI7hMfaDQEbAWqnFZQJ6+X7XqEyofr6C8dien/eIWSK6YK031vALBhvopSG5CvP1IultTLyrqTdDGPGm3JUOfsyTdk+zitoqe0dA+QteCc+SJlq+VkXbBpfhr+25dg0+txZoLzN+FwGatVFh/me5pO0Vi627QV5RUsQmA7SMJlnaWViPdXDOJzkcfo/5W/FihXvDDHgyzsKfiscM/NvCaHMuum+rhj4e71cNwRulcantwqUgSXVjXGuLCnPH7V+1w7vespR22XrlWDSWZlpvobCpjb2BkQ6h/upzLycPPTqWdlg223z+3QQ16lfC/kb4S2myTY1CSn7dBy8vCTO9ltJDt6Vt/2p+Vwd/lriMjm5uvK68zrxPhMFlYlp1RMIIZzq8fo/9A/294dQ38RjftxSq8Ljo++MRiiQBp4boXW0qk6QXrC24zvl90qqHVJqkzk20nhmLtXnO7tD+pKiaBrnJUk7es2T1euemecQMiXlevxwKwORr8fFZX0q5wXAYN223eYoemTbq/1TelZ336aRtmdlGdK26TVNNgPflL19rqwdBb3COPNsnZ5JyvKkIfHZs5l77vl0G/H/1O3D7XZ7jE74lYK1+qWGuzgbnymEFYoIAjdMJKH4jtTzEjhcm3zeTOhW8CaNvk2GLwNBumb9pWfPglFALZ/PvQI1FK9wXlKWYrnmvt052HjuxmYVU5+RTXavEF8iF3s/e1ZfponH9tv7Hc6lnpKeQYD4hozNc9nxeUMmpTz+3MSJp1DM30tZDbljvDv69pm0smGoDuGNnp6e//Fbh9vt9qfZzYBNPlxpU+gWBNIxvtGYr8Sa/sEyITLwTGfaut4UfIVg65dzXw7W"
    base64 .= "lS1ZdWpfIixfRqNcn8eUVZSJy9MxjQ+ufV5pGmn5WASKBTRfi8UulZX1jb8v+cQbMGlsHUVQmPv2+bCMTuldXq+PnZ6hcfTp/HUpzuT3crBtxtUqkzcnvpRH9TQrP6VlA/3MunXrNvEY/m/+izFuHkKYg4XbPf3+IUshexASfqb0Nh1fN8aNJq1X/hKIpZ5OZWh6mIhy9z0RiEIiEcC58UTs2NqXbcvQ+iyZmDQCJDjv1G6xYsVynbyKMpG8WF5BFnIsyECIDdOW8tm4whDQyljArnWYexoKshQZZ89mJpItIGz7i/UU2tZoh+9TRxz2XK69LOy1bUejLte3Ih/pi+yZa/JW5Nkzg8SvYPP83P+4+YAQwkXi+vt3vPGBelEOz+L2YUp5SnHJrYJ7hbJMZwmYsvwisEI9DTC5/HLt223Hkz6PDaXOboRC+ZrftsXWYfJkcpB8WTn0nP5ZbVlYjnWFXV1ybtvZCVSl9kh8p+cs5dF+75Bfzi34s7I6hQ5lKtEVgGdJK3suS9zWyhfIB65VP00djbmCDv2Eq0HmmxOZbtARv3AUQwRPfU2McYDH8n/6Dzb7eNdfG1RopDTOCssLwpeDwQDUTyQ2ysJ4diE5TabcvSm7KddatkZ6Fy/MbDvPptNg2m4VCOJt53aqT8rveM+kEQWS+Kw+Wwalzzy3jBBtvCmjkzJm9TT6vNkWO3TTfP6ZfCg8k5e5Pr+ty8vd5jdDuQZ4jNy1r01dDRl1arcNJo2vr0Gw7nk9gdty9LlNPioHj/a9gXs8nv9Tf7DNsK7ptd68ojeZHX0z4Zh0nkS8cEsWPS+rACbJ69vDx1J6SwaN4MsppPdlZspaUMpS2zLFsEdrYTyh2nr5vAQMrdde++fl617TFILU5fsuhVw3rPeUpStda75eZGzyQtul/ZmMnZwwXak+ezSytHU15G6ufZvUVTfpvc4Xg2lLp74sBX4m/exYXdeHeVy/5b9Yx8PE9UdWNA9phZuB"
    base64 .= "wYG6U+Mlv6QtKsSbCgvSF8bOvhx/7YO9L+1yeWz7MuXxx17KbBzdeUlWQgiihG/2rNpO3x6O71WeHfL4uFI7bbyXnZSh+Trcz8pqxDWfs9QOq0+2z7LhhD/yeXFYx2l0S7lvly230I7SPU1TuNfoHzdfkz231A0h+8YAfZyUsfvCunXrNvLYftO/devWdYe6flwm/rRC30DTsCwNN0xmNxsP1iE9lqUTHC5NI5/tyJQmE2yn4YAHUlZuk+UbaUtlFoitYY2cYnYsz7xLL221MvbXxXh3z8cV2+Hz2HaX0vYWTHukLmtE9GjSNYi1UFajHpPGpoXzkoHxpNqoz9WdGTS+541co10F/YJny4ylK6PTdXaPicpeF/LRh07bbfECfuTx/aZ/7Xb733gc0bQ6HmSdQiGNAqRwz6fRMrzQzLl2ZnGvtVG0DpOAECzQVElMGg9mjfftsuVKnoLs7D0MhU5utINDSTEa8irUpfG+zZ3a59O5e9LuTve03EIZEA9B00ldto0+j4nrZF2lvuLz+HLc86memLIb/Wuu5Rkk3vcF3i88R6cg5UEe7U/7fUxbd6Fd7pmFAMQLePY//dZgCOFGcf+1YgOihnA6hFJj7VFAUIq3s/4iFBWOL9cGay0KgrKTQTaf7VBM6/ZndwSatM22wZbr03ZqN4fsGeXIbe5UlrqvVqa2DGmLiSspsFOkZt5CmY1g2+XvdcpfijP3POiz9vq+kXsmLgOSuMvSTp/XXrv7VF+hjY1Q0HtPFK7ezOs09yBtUY4unTmXlTr4Orq8K/BvHuP653+qC77kG0PswQ95cqHQOC/kXhXCK2FRkIV8HEiJm/H2vo/D4OOthTHgKAKJ45KwreBNh5h6tCN9eXyeyUjiffrC82A7zXVefsG6cJnyvTl9kxDjgfQoSD1wzyqVVUzbFlU+lplXRNvG7Bk6PG9mEPiYKbgrw8u/8dylukplmXTy7P5ZbBvyz3f753L1u9DoSyhb9o/4"
    base64 .= "viu1u1SOOW/oRSGvegFpLuA2j3v98wQQQhghM/+i4J2sW8cG8rUXRofG6r3mQ7O76QhFlNJbhkboLKBGfHFpLEsjCtmhPLvc1aHOTnIs5uHPeWM+vqeKa9KWlLlUrk0j8b6sRht8+aYfRDckHtNJnLlH6VO+VJZpn4LKPWcWypY+mwvCduTX2AYGXx7PdWG/Wz2x7Tbl49GTYIqDUGofpfdlZffpu5mmvRrMtZU3GmSnT0mWKQ9+lw9+fyOEtfCjPIJ3zwEaCb/TV9f1S+r+u0ZoQ2xlHGx8J0XPgn/YtxC8gJFd/zNlloRcyCuvzWYd1gvz29dsGx3RqT4ORG7NOJvXAjDL36lNhS/PShn2aGVnr/29txx8+1x8pzJFfqQ39PsQPo2m7eWelmHbIXX7yWVfXidZFvJA8H1WfjZpKw4n5SfYvM7KLyhhXb4ce+0NId53e0xc3rQi0KqPelMCaLfbB+LkH2859AVmHWkaIo3QePcgGXD5vgezDchu9kELaTvmN/GWNbN7/mh3waFCpI7D8Te60PjaNpUreWLUIwa4b+I1aDn/bUHKpZDO2wj0vHzsCzjXZ+DnEpkUZNVbX5fKaARO6/vEKzuBkK/t83l5NZ6/GddbsOWhjGy8uafpbP2RgvQpppOAcXl/ZG0XPZA4fH41Djwul0k6lUsigLcYLP58v2ZDNTynVwXruv6zx33jL4T2mZy4IyNpZQZEtkI9QvD77b0SeSC+xXuWICwremIq5c/aWmJ97sD/TX+iP/+tf428jeezz8/HDKhGriov6U9OYyfV3swie/ljft9I+vvvffa39Pc/q4JO5SIZiJ6aCTpPAN6yZ/3g+gSuPdlaOYOVsHHr6Id5etasWYPDgI5/dV3fTx5A2u+fdaBThEYDtKH2HscVxj+NB+LgSaPRBn+/YH18+sZ4qRDkb81DD8VVZ04Iy476RVj6nR9ECK9+5wdh8Te/F5Z863thybePjIu/8b245OvfCUuP"
    base64 .= "gPDtsPjwb8VFX/5GWPSlr4dFhx4RFh/29bD4y9+Miw49Ii485Gtx4aFHxEWHfC0sPvRrYfFh34iLv/T1uPiQI+LiQzGERQd/LdD9I8LiQ74WMRz6dby/6JCvpQDXX/o6HQ8+HAPmgfxfPDwsOfjwsPgrX4/LTz45tmbMIlQVhzRJ9hCKMrH94tMWdMH2Qam8Ng5JY+x59PG4/Jjj4+LDjsDnhGdY+IWvhEXQ9oMPDwu/+BUMiw7+alh4yOFh4cGHg3ziIpQXyQ1ksRjkRXLD+KVf+gYFOD/kiLjkUAqY/otQ7lfDK1AXlPXFw7FuSItpMB2UKUc5Pxz7ZdEhR0DAvAtR5l/HPlwCsoe+PBT6BNoB7Tw8LvneD+NrV01K3gvJwBBAJjs1uFauNo30gzV4GgrXuaGlnYE9dc93POb1L8b4zrqulyoB+EJ9cMqRWd8C2LPy3IM20rl4Sw4+faagNq5ECqZ90F58wcK4dz0vvhQX/9tnwpxq/TCrqsIcE+B6pglw7cOMqgrTOUiamVUVIR6CxM3mAPdsmaVyOQ2UUUxbipP4Vz6wbWi9+BKCzsutIRMjK0uWDRlyKHpyjTQwtGIXmMn1tfMujnM32CTOqioJKBsrIyvHl9J5hFCSg312kKspW+uQcjlIOXhfZOzzWFnaNkKQeN9Xkv/FqorPVlVccvSJ5AmAjiUXnYlA5UbX/EvVyTCaPhBPzXhc6vab0KE/5P2ASzzu9S/GuA+DH3f/2Q7uaJHtUc6hgdBwAaEnA5PHs5TmMeURUE0Z7uGUEW3weVwwHYHX8NeaPiMu+OB2qGyzqz5hTrVZmNMFYdMwp2vzMLtr8zCrazMKlQ2bYtxsvjez2jTMwAD3IB/Fz64gDV1jWXAf0ndRfhswD6Y3112bYtlwpCDpNw0zOT3ch3NIP6faNLxYVWHF6PGIPassXh5Wdo2+tvddWivPRh4hALaA8Pf6H6+Ks6u3xZnVhnFO12Zxbtem+qwoR3kG"
    base64 .= "DiRHCile5JzyoVw4XuRFgeUk97ivZnVtFjnoPSvr2V2bRTxiuRSgnzCYNkC81GX7BPLPrDaLzwDR7DoMxwEyFODhk3gCIiueB0g/P+9lnMnZ94Xrp0Yfpl2Bf89Ab5f/6rr+Nm4a8A3wFVhw8f1iw3wjOFhg9m5F4Lrg7pj0jQc1webLPAJfHs3uhcWf/Cxa+tkVgZOAD0GAa0lAOntTVBJRnlkCbFaSpKRWKZOiauA8OeBNmVk6o9AmrwUPtq/aNDxbVWHphPNzD4DlZgkh608ns2yMb+YLihbHy1bkG2N847Y7wpz1Nwmzq42AGOPsajMgASNbeSYGnIBaAE+gyuTmSUGCliV5DTkiWWo9Tq4ZeYhcPQFIHpGzTQ/36FnmVZuiJ/Dq8NEkfydHkVVmaHFFIB8iyHybpMvi30qg9DIRCJ/xf3eRAODXRswEoHoADXb3nQyN433/fkJIr32eTmVlIb+nE38NZWvTshfXZZU5tT2Pg/eqoTxoH1qmu+8LM6v1wly2+tCBZP3BkrL1NkqG50YBkvIxWA0gRcFQScAjEGUT5coULldGWzbltwondSePgJS0T5jRtWmYXm0SXqzWj6vvf1CtTymgjFiuRbIVhbMKW0inRIL3ctd/zeP/CLPe8d4ws3qb8YIY/CyTHHS5rGd3ba4WG9PzPSJY3wfSN3KdSEJALDKzoEXgFvo69Yclm1RnehbRCzICc6sqrvjOD3BpCFcLCjL1ckwrBDAMyGXbwGEpmPKy9Pgd8YC/0p39vqBdE2y321ejB9Bm9nmT2d3MCviZ5A6hqWBe6WhN3K+x2rx0TPl8maqEHODapskFQwSw5AdH4Xhubtfb0d0XEpBOzZXTuH0WrNYtFSUTkuC0qvySDpUtlafnVoEt6OG+KCnmMXXgsQ+4y3F6tWl8qVo/znz/1rH96qtEAIX+RBJk2ahcRHZ83lBcK0tR7Ea/JnJtz5kX5m67Mw6tkmzM8xuypednUtRnFM9r"
    base64 .= "c3Sr9VrknsnYuuSGAExI8QbgfA7lytBP6sj6Wttt+ySlkWsYer1yxLfx+ZV8zUYkkWlmxUmGPAwofHmrg5wb8SUscr+xgU+vCFsCqOv6biKAvJLitVOEzDpwyBTKnSeAw7XcN8fCxhh8qIISU7mmnqy+JHj/HBigc3p64vz+u4VZaJ1YIW2nWpBnFhgCA9IoWxP8rNCqZBLIW9D8ljjcGJeAT+CAsb2UkSskKnicWW0aiQSquOCTnyb3E9a2jXyKfWNCUVYdQifSx3qXLY+vDP0wT9KxBTaAzcBjia0JfhoCyLg9e34qD8gBvIREiixP5w3k/Ufx0iY7HMnSeNK3bcZzug8eJEwGLjzi22BxaQWmk84aYya6T8PvNA/Af0V8aWAsKuhLWKH8OAyIMR7dIAA4hrp+TAlAFYArLuws86Gjlc1WC6zlFnBaZSPwewXMrl3b8vy9hKxM454+/XScvf7bw6xqk6CWxCqAUSBQ4qQ47A0YCyJWTRVPgiogKPGmMP7NlAnrMwRA41VSVlXaysxJ2DKNReJ646xqMySAV487iYCoMmiStJ0PkDirTA05FuWZB1T8Vjsu/NTnecZcxuBpIs0CMSMEQwSUj8btOpzieAHmLCY9eGY4T9dMNJLPytqC2xGAeH8W9BSS96ZxGWmBLlTh1e//mHCPy69N2Xjj5oIOAXQykO+VMZBf9zLkxrJ4JeDMEgFsVNc1/uAHZSBXPFXeBKUNXqnelPUM8G3ZSRFTXbbe5rkNnNeUJRMovg0QxEVddenl7J4ahcHOF2tgFIhcUJghVhBbRRIAkzIl68TKF2eTYqJyarmqPJRfZ5qlDFNesU5WVAIFeQpzcea8CqsmT8WH9M+uMjDnOinIfWdfWikqss/P6eVv8Xd+qODPia0EaPsMNlAaIQEBM1lcMwHL1h9lCyRAhMD1JuBTEAufZEp5WaZMtnIv87jMORGFpCN5L/3hUQL+NMOf6R+cC7aaeqnLgzgRSCQg"
    base64 .= "/SD6nOm0LbuXORzcgsw/HhBC+H2DAGKMm9Xt9iwiAFN4wRU3jW1WhvnyyjGfT+PL03L9Q5DA8vJtmR3uu3aWFJVXpsOS74qiegIQkDGAlQA0OGU1gLekYRR0NlqopGxJ4ZKCWgJIpEL3MB3mlXGwVXAGBQJj4zB3o3eEnhdeUmXMZM3nau3lmt1HImk6z/JkfZMHzMOkuvzE01Cm6KmIh9LVJ5+Jl3vSfk0nIDUrA7qiIt4QgS7l3VRIGY/oaVV9JD9d41EIJPVNSpOGc0LIsgyc9ZXpb5wvwonBKiz96S8s+GkSvSEv6YOSQcVrtvq0H8B6ANoPRt4YzP0yJokAYJmRCWByiQA2r+t6Nk8CFgpJDNMAs3Px6eGo4jTx4cqwD4Lf/Jc8HOcF5IUl13bsb0Kjja4MnKFGN7UV5g/cM8yo1uMZ3j5BSCApHyttUpiMAGiPgCMBo9xiYcxMNk9kEZDFItk8aiWdBbOKa49kKRMBwIrGvP67h9jqIYXspU+TLN2xdF6QNQQGPwJg9dkXhHkI/k1YdjJ7nssRn7PoBQhI7YqKJWcnYzrSsmI3eWdYL5cjcwc0P9InzoCjkSkFJGYD/kQGOiHMbcjBD6RWhWW/PFbBn+2izWRtdRzkKLLEo07+GdcfQ4YVS9Cs570SQMqrBFDX9fUlAtgshIAE0Gi4qdzH2Xi9L2N7s+RWzOPzKQkU6ikB3V9nbTDHUl0BXdWw9rnnw9wN3xlmVRsbqwsK1UfZXhXVLOvxMCADfpMANIjbz25pUiDKI5Yu5UmW0ll/QwL5cCC5ohBAKRce/k1VSpV3QWa9xnsPCuNSWqNwBP7J08Lsan30QAh8SabyTAw4fl7xBvLnkWU5JQCdPDT5hQD4GvN2C8mKHNO6P8wLzOzqQ/MDWk+y6tyv6l3QMe9X6jcH/mNOyCw/6n1JpoyDAo5KoG8QABytfnuwZ+V6feey0AOow41FAqjrmn78wxXcsZLUkMR4cA0ThgWF"
    base64 .= "K43H6aHg3KRjJdMHVsFR/sbOQl+uEZJvAwQZ40KnrbriqjC96mJwWYUyYNMxa0YAYU63tVpWkdjymPEpKF025mfQ6zjSKLdaS1VwVna8n7wN3GVo3GGxULCCAXMay8ZPxGeEP3r2JA91/TOZO9k5GSuJNOROQ6k1Dz0cZvbZIswEAmDw2vG+AtiAUq4tMRLo8iEAkyHKkcpKeYRMSC5cr5AvEpDUg2QkQzAk8NSGtKyo438bMI4CgH8uGogqvHr8yQh+CCCfhjxF50T/jdVX3Sa5MuDZC6B9AEoAHDBOtul7AugUGC9YLhFAfUuJAGAIMFcJwHe0gLVUQUExOimU5Jf75MI060IByXk2HEiEYMsrheyeaZ8sz0CnLf7+j2gCkBVJGJ+UkcfZrDCirAjcbgNEE0Q5RfGFDCQvgQAUySi4tWwyW85xTVfVWEbOm4iEFBUs0+xqg/DGfffjQ/ohncjFKlBDVtLXVm42jQYCf+vZ58Oc920VZlTdefs0OAuOpOW2QyuZ5eDD+7yEmMkqIwyeRPVELl4H3sO8PARLwZYl8qRAKy5pTwhfV7CbsQorTh0hlj+TTSYniwuLBdX/pNcIeJ78E8OYwEtf9yFyyA0ulmPqKWGC78sQ4NYGAaxbt+7tgQnAs1fpIfzYwwchBRSGbdybTFrQA3PQpUc3Z4Dnro1YVjOuRE6YFmbGW604Z9AeYXq1nloLUVaxStzxOuZXpbOWWBRMx7qieJuz15CU0Sq2tXByn5S9E/hTsBYQykjDCQDChmHue7cJ7SVLmjsAZXimMsvl0ineegu2DAT//AVh/k79+MWY1K7s3HlXlmiR9LL7vDvQyErS0HyCKUdlwnsqMG3TkzPXvIrDKzmJEKguSz7iWRnLP6faGMG/8oxxCv6G7FDn5Np4oZkuMskmXUaAe6sv99J7As2JQTWmzisQrNGRysN9ACGkz4MJASxfvnyLEAJ5AG4bInV6uZJSGh8ablEmoDw/fbrJ"
    base64 .= "lqNCULaUoYCkKYHceg+SX/YyyPLfmmefjTM3AJd1E+MyGqCKkvIMM68xNxXOuLlW4ZL7m5S1FJAsGCze/dc0mSfBbqy1mloe5O0K8/c/EJ8RIGrJE+ShczI8VtX+Mf1AxJ1kl+QuMuZNLqtXh1f2+ki+3JcBX9qe5Naw8JYkMS4Ro8xtoIyx3ESSskw6G4ZiMpnaqNsFvJcmY0WWUA7tr6BNYNajSpZ/Y3zO5WPOIqMvcyssM6t/ek1HAi38K4zxJV7AT8RA59myIL8p6CcZ8/4VLFijKcMN3Ql4R4MAsiEANSgHqX/ATnFCErohgeLkWr/N5gVX2u1kyk/zBOU6KTSJQNO7ePhbedmV+KopTpqpklKHN611Ur5csUX52IqJK2rGomzJG5aGFFyU25Wt961lI0DomrfEJU8FnwU2AC35xW+IAGRN32zkEmuuLj7LpjePLg9tXkANceEhX8Ftrx70dk5DZYoboNK8hsqVn0NIQD0gTps8KCbLjFByIpEjhLShx3hTWHZziJKsvUzysVfFL4XBpCZa/nETFPxepyyBipyEAOA3+7JjvtGH3H5j4dUTkOVABn+aK2DLbsgcQkYGLogHEEK4s0EAS5cuBQLASUBiC36AxkMZd9BWZsCbeQhCAKYRWR5/bc7tcMDma1gsH0xayidt4xdU2ANY/IOf8lq1KCB7AagkTkFZkTNLzOdpvJ8UMpGCxifQoiIa8PN1XrYEp6wEDi2rMWGFBNAVV105CZ8xfQjEytXJqaE0/joPPH8SF//0F7DbUJdOZSKSQGdJFAkAN0EpARQIT8b5MtbP3H25NveVdAyZisdgQy67koyT/HEOxRDAXCSBjRD8q8afrV6V1d3kLTn9puDcdwoI9owETLy4+QJ6QxQ4EWjKR2Mr/VLoK8SOuW4QgPzlk4CJABpuBD4sVaok4INtYKNByWVHK+QFxtfCbD5/akNKI/GJuCg0PQnd/ovCnT10b1wvVzfTEoABKFkz"
    base64 .= "UUY7O58CgdgrWJqwk/KJLKgMtooUGnlN2aa+RCimnTpOhfNNwuy3bRbXPvkUKav9tqGTZVM+7ntyJoiiMXfGZaefEcF70uETW3lqgwUjy1Yn3Xi1IpOfXQWhmXpdt6cJWH12en7uD5ZXDnRDOt0i97wu38+JRGQSWDwBGPNvQjsqx58tvNeUj0zWWc82GZ8c+OrmJ4DL7D5O8iHAOb2kVWIQr8CW3+xDwVfjngwBQkhDAPmDScC6rueRB5BXkI3L+VjyAFRJMgGZNAzoxvyCNrrZYMlPAM/LxVlSk8aTDwRpT2JJcl7XvPhimLHxu8JMdO1ya6/KZBSH4tJMdprEShbajmNtoInAXNnSeDaBXuYR/OSfnfBLcaTAorByji807dAvtl9/PVmqDrLxQfut0zZu3Tp9RZxRdUXYO4H1CtB1OGJILQOaIToFPD2bApXuEwHAUCcF9QgE+NoXfjLVEqumpXgZemWgV/kxofJSKpApTGyuGEdjfp3wU5mKbOA6yZlxwFZeLHdy6ZPFz61/thSoXoOdG9Dz3PiaPvLgdwZWdgLe7vFPBNBuIwGkggSsBGwoOAN4L8qVWIrBq0RQmuizgmwSiz169vUTgtk9c07tp3PozJVXXc1j1xyEoowNQnBk4MNMWNICMpDxJqfXeMzbHHvaepUYMoJx4NdzAZIZb/N+9Jc/dyhZfwByQ1lzxQEZ4YgW7xXkKPkZ/K/ffV+csSGsxW/A42OWgcjNAAzJTCc0xaW3R0uEJo8CHQPv7U8egOQXmVAfcB1GjlKG9G8iKCAMR0IqX/FiYGNYFZaP0tl+nXzT+SwHNg4O2Oq2s5VP7j2ShFp5Qwr0Or6JdwRivTTfBulXMx/AmLXvAjR/JASGACEEnAOQwgW0Anrvjjce3oJUG9LMo6zUSGPifdmuXMpn0+Rl6n0IZvafFTksPeoX/N0+o0xqFQSEzVllWb+nbwbIPgEAvn0/XcayxvoXSCMjFlZOq4yahhVT"
    base64 .= "26jXToH5PfRlp44gAkifo27IEvsBj/l97XsrWwZ/z5PPhNnv+gANm8x4n875Gbz1FVBm4BWZ2Am9nBy8LIXskkwNWLkNWIdOEiaPijyPJFObL5eleDG0w2/lyDFptt+AX/DgZJUBFi24Wuxk3ZEIBNQMdgW5eAIG9DY9BR4uOAx1Cs4Iyj6Auzz+kQDa7bbuBHSuQ6MwuS56Aw7A5AW4vHif0oki2jrJa2iWr8xm6yi0lUJhVpTGcGH+hz9Km1ZYQa1FSZbDKAkrI13zkpPez8FPyifj/bxstZTZUlehriyfKLfcM661yQeTcS9WXeG1m2+lsWqHV0OtTIrkwN/xMzsmY3ve/DB3h10RGOLmJwD1AioBpsokBzKlSe9fKDGoBc8JwXsOUidZdKnHEnDyKFS2bugkMqWlPt7ee8IpavkZ0LnsrB6S3IzVNi69jO2ty5/P5vN8AKap4U9n/S34k/tvCCPvT8JRu0ROek4eQH2Px79sBdZ3AaQweVhVDhcnjRBm1Hs62yyCa+a3Amzctw9m01mPxLZL8hhPQe7bV5OhV3tmzQ5zNn0f7v+3CiznTYXJgUmKmEiCyEB29SWgShrxMpInkCa9UhkSckuoR0mv7WSLZfJOrzYMMzZ9V2jNnmM2ANFQzspTPanShB/+AEoiAPQkVq6ML++xL78yLW8gJnkxGaGrTh4AezNMrAJ8AbcSmnmOXBbGakswz14mAEmzeZiBwXxMVNoqZTNZWAKA9sL23rkw5v/NcWr5BfwNOVEwgM/H6nBMX/7NAiAcDwJ2Gh4g6PVe8GXKuSEP6k+HAY8v12YeAtzt8Q8E0Keu65lCAI0COZQK7S1kjClLEk6giSiYOHqrs0P9kKbRSc69hQB/r91wE779l9x7oyACdgdiuZ8AZ6yHJwhriYRQVPm4DLU8rNjiXbDCzkBLxEQkIJG2EuCS4vM1WP+ZQ/ainWiWALxcOHjvCoP+ci4v97XbceFnDsb9EtROA0x5"
    base64 .= "dgGRA6MSgMo4WXIkLymPn0nkIM9DckwEIeVZ2ZEczH2WOwB/etUHA8lS2krBDlVwLgO3UFdhxa+PycHPBFCWm953ltqO33XjDr6QAfBuI8glCBNQPHKAeAGePJwHkPUtt9Fjx/cvE8C9Hv9IAO12GwmgWYi/pqAuiBxLQH0TMMO1EID1GKjcQnlvJXBaWgNPG4xkLLvsxFONK2sUToGZlE5cUQWuUbyUNsWr1cdPWKWtwEIiaiENeAUkVD6cs9IWyk5AEjc2tQe+Q//KN76r7n9ol4cAeI2hKTv1lkhUcfGRP8G1fmonuOoGSNq29Ez2fgK/lZnNZ8qxxGLlquXI8CEHP9ZLfUGvALO3YT0ATwCWqMjth/xVePWoXya338jMGxFzT160agRd2mPQMqAd+Nnii0eQewY6FMjnBXRvQNYmxJHHlm93IoD7PP5xCCBzALYgW0hjHO8aIBULsH3lWbpSwHsUPBlQsNdyno5pq7DPx4F0Oi74+L/hdtkM7E7prKJlbjrHi6VBBTTr/RqPs//GE8C0aaVAjwYkAiBUYA4p3rrQdJ1b203DC1UVl517AbntKE8nW/CSChtHZHJU0zJRLj+N1vrtGF2elybLnMy4XZSWn1vkyPeVEDJrbpbnVAYix/R8DQLgYOUjRGHBD0dtl4CfVwPgG36wyWfp939kZvvl7UlDlnZcTUcEpFh3P14nsKKVRuCzkVfQ4z8FvPUG1AXQ4QHPD/AEYJu+7yttMe2zbYY2irctbYfQ8ADMy0DvqOt6vuwDyEhALXUeZxsh6e1425JC1lAFuhEynnM9MmbVh6L7VB5bLizPEY9JR+01QpHx7OLFYfa7tw4zqg2T8pk1bLES6rarG+qVjgEO6ekddFb4phKra+s3BjHYTXocR8MHPdXiSZ3ULv7OXbJgeI1gAkXfILz+4J91/I995OZW7PhfZJPmb9Kk3+uXXRVnVt0R9klYEKbnZzAqedHcgJCUWH914Z1cbF4K"
    base64 .= "jgSEMGQyjz0jkcns7G1MlBX3gSUC8R4gn9TB+Sv6kg8smy757g8aE34ZwDIdVX2WtATMbLY+WW6eAFTrjqDnIAQgZCAhEUE+lFBPgAhAiUdeD5Y2KhZtu5n8G3MA5l2A97Tb7UU4B+C/xiPCQPDl8R7Y1l2yZTQ+Kpp5CXIuD0BxpXL8PV9mdu7aiop9D3z/H372i8bYadJKLGqanU/gFWWyCput6evW3JTeKKLk1zJK+wE4H360gj9qKe+u0zfuGBgCKDsHAOVuEGa/d+vQarwB6IYBhX6VIJN+a+68J87ZANqwPu3CY3LMhkw6sde00vLs6bkYpFYeCsS8fH1GJWH7DQBDAPzcGmjHoMiM6uX2SZ9kXgB/M2HhEd/KwG+9o4brD4EmRxl8DEoGO0zc6eaffLyeu/s2iOUn8DMLcHr2IhqrCPnnwiAU8ZoFxgPP8TUJAH4tpK7rhZSgMH4oWVVfKV9bK65gZaudGJWvOY0Fdlo2tOWQR6D1y/2iJ1FoGxPAsuGj+Ke/nEIY8IsyqvXiNNZiibKCJSLgCgnIZqDcglsCkDkBmCNIZMCgwHuby+ev9XVVq/RCUNomLLMrvLz/gQhhmsXKn93KBJXb7/bj/RE9Tz4VZr3jfWGGfiI9X+PPVjD4OQTghsTY4ro2Cgk42YjME6ANaSohwsQekTY9b8qfyicCkG//CWFT2kQCsMsPhjYvH3wYWc/soylG37wOJfmlZTx9O89YaEMABFQGulh4uMuTAe12y1h+dQOYH1KZfk4hlU0EkLVZ2lnYMMQeQHMrMP8w6IK0CkCFNFwgU0FJOP4egTbFZXsCtCy5T+cZ6P12XyUUBj/XJ+3MSYru4z2e1Frw6S/iD0uqBbFKKMt5ZqIoKXbuAdixbCNOrokQ0vAAZqeVBGiSEAiA9rsnqwgEAD+dBXlp/3wipgYBcDvhmV79+W/wKa38RT600y/Jzys3ZGzPnx8W7tCXv+GP7aL6ZNOPWFLxADIC"
    base64 .= "SACX57XySZbfEkH+HApSJQD2AGBYxN/xE2uee1SpDvUETBmWnGCyEH4UdNEXD4thzVrUCQQ/rxgViTOXpVphBbshBAEtABUikquvLn7pLxEABXYKMivvQY9Bdydy+zK33wXoc8R3MK8Dyx98D0BeBrKueSogWW9/FOGkL8oyENHKy/0cnOkcysg9BluuJQNPFJYMSgQE5UiHwl9r5co4+0O78DZWY9kdmBLgeCegKLIqG8zuN914cTdJOeU79WrN8T5N7knaRAy55fS/ekPWF49KAMm1hmfBF1YuvRyfM8mrpNTt/NVgdvvDylXx5d33oV/Xleflo1h9IiACpQVrLkdxu7mNHBTQTAC5PJMMtDxTfzYMEO8B09o6DcjtNccxgeIv9r786S/EsHYteUpm2TPX9zwYYDUJgCfp1FWnF3oExPR/+mux2adQ47WygI4AmACsFyD1FfYXZBgAXGWW3zwHeQCdNwLxZ8G5UBMyV1vixLp2YBwK9l6ezk/yQSDXNF1nBFAAeaPu0gQOm//Vf3skzujaJMJWz2TdrbLLxJIBvnoCxqqR1U7gTSsAZKXIGiEBUNzmcQa93ZYIgNeqk1VMpEB1OoLh+YpszVstMPygySZhzd8fy8b/vVozSUOOEf6ePa7123o9GClO5iey9jW9nxyECaA58Ok6AVssvE/LBECuvQE2lZPSq4fgiAncfrD8Cz71mVi//gZ5PKgviSTVsIlecYB7sB8iGOubTQLqOQb9Q/BnZr/VbrdaLQxCBEwA4iswY0gJ8F/2DQG3rKgE0CR6jwG4r3MAxWVA2Ag0PfMAMuvLwQPOVpaBunTPuedcXib4LLg5A07fWxuUqW0aWda64GJU8tzFzxUS7smXYcj6yX5/uM9HBa6x2JRf3H2yWAx+JgYkAMkDPx0uHgPtVjME0wBIAiNNVpJii0WcUa0fZv7L9qG9bHnhE2CixM03/MT6L/nl0TgsElIhYoKlP17+0zZhO2lCEocG"
    base64 .= "svsxJyVtOwZDFPos7vm4DCVAU146R2DrfEBWhhCAtiUnEWgneEivfPxTMbz2WvKSVLeaOsWGzVtYXpYTQGZW2E72y1GhT3gnBmi32z0QWo4I7BxAWhYsAN4TEfSv3/ZdwAhgg4cAzUlA+7sACE5234UNxRKLxc/cDBv8RCEGjhOg67EAejdMUGYrkJEFu21Lo0xW9IXf+p5+AERCUkAiBPuNf6+wiQgIyHZSipXfgp3df/pBSyIF8RoYwGr1jDXP3PxUv7jfdiwuJASkNv8T/0bjf/sJMDvR5xSCf64+rBh/Dr8VCV5EqtNaWW6LuuEMxtROIwPbZltefhRgGvDr8MCXx2mpPeRVyQdatS74Qm8iSOkjqQPkM2+fA2K9YmUCvw2ic6xj2SSfDVlc8gB4VV8sPth0vCL8438EfPjH4G+3Wj11jedKAkQUlInZQ5cWhQDMrsKsbclQpmOGT8ZJx2XAdevWwRwAvw7c5rGRY5ECU0roNObI8hqXPndNJF2pvnStQw5TXifXJwug6a1WmDuIfgBElvxESWxoeAc43pc16uQeqzVXhRPgCNhhsok9ACYA+bJwGkqIFTeWk4+pfgkyBGAwMEghP34C/Fe4hbUJeqcIYCna/E2E1VOvxw+iwjsE4jLT+JpBqOCj1QixvokEpM1JBvil31webNWNjPn58IMdWpfIQ/LY8rWe9NsKEsf1U7/xM3B5EAeEP//D+4b20vwXkhu/VZF0C36KKwcZu/m69q5EgEcFvlhwhTHdUICzxQfLTyTQbvfUdW1JwBAAu//W5TcEBG3xcWKcG/qf8CafBS8SgH4VuLdxuy0QgwOzCDOzyMqwkE48iPw8K8Ocixfg69f7BfLxhILLW9OnhzmbvActHSofKhArMgOMQGYIoAEEGg6IFVcCSMqo1j8RQVrG0yVCo7w8WajKD2mofv8qMrdTFF2B2Act3KrLriQCwOfubPllPgS+4T+jzxZhevU2dPllPkLkIHIh"
    base64 .= "YNFXdFPbDQGIjBJIjfwSuWXDGxw6yH6LTH4sU0onwwFdfcj6ywZuqyFOICIgxvm77xXaixcT47E8/I92MHAUWDrWF4B5bwDjlAjIWou7L9P9FGVdfLH4Pa2WIQGIA/dfCSDz/5uTgD7kbWv2ed7/8j2A9DpwNgRot/V3AQi0DHIuRBnGx5mK5Frdc3ee5ZFrJgIbp8GW3/nBGnFp8pD6/rXrbqS1beO6isXorFgGcLxkRzveRFETAdDwIP2ENS5bieU3BJJAAOVjWUQODAJII785YBVcZ+ExrQXExmHWepuENx57vOzeqjxINvDXM2NmnPUv24SXqi7eKisbbOB55CUkaXMiPq1b5dZh3kJALSSVeT1ND0Gfh4cCluykXMqfyCKRR04OEA/DOAD/nEHDQnvhIhwAloasYrzSDj7a229d7ybYkvVnCyzuOjv8RAR1XfMsP1p4CGsx1Hxst9cCCdT5XECDAPzLRY12WeISDBSwQc+uvw3Y9ACYAHQIQMA3hRQKFSEqKdgK/UaTYoNy660d0pvV9+0wZES/C0DnGsc/Abbs+FOyF4DIiuYKRJad178zZW6SA7nKYjUJ/KzcyQswPwWWAgHArDTopFpSYKvgiSzEqhJQCFxIah/aKdSrVqGik0xSHyTZkOWvV6yIC4bsyR9DgTIA8EQA6s0oAaTdkUIGKhM+aj65p5ab2pw8ACFMJ0PNL+CWPhECSPKXvNgmScsyEVkD+GEpc37/waE1d36SidMzoyNNoPugAMyscZrxS392CCCgRvC3Wi0A/Ro40jler62JDGQY0CCA5OZTvcXVh9TOBm4yY8u/DRhjbBIAvwugG4GyjG8CZp8+8wIkjo+NOA9ozd8pnsuRsZwvLwuk9DDhtfDAz4ZZ8BNgRmkyZVOFFkVOxJAUvnkvKT8Bm0hEJwPTeJbBYcthkJsJLV2vzpf8tL2i9AkQMMZd8MlP44SeVXbvZYkgFn/uS0qE0n6ywnSdeR5pApCJ"
    base64 .= "QOLT/cxiZ+205VAogZ/KsJ6ClJnqI6ISbyGBn+VDQ6xq00if8a7Cgl0HhPbceSgTtPx2BcnoCusOgspPqkloWNwUzER9mgYUAtBxfQvATaAXEmi32muEDMgboOEArgRYDhDgy+8G5GD37VECsJiQa/IOep8DUALQ3XdOiTKAFYCLFTIwm2DMrTXdb9aRgqu7Q7p8u6O7xz8B1n711TBvy+3DrGpD40pbgOcKppYHFdAqt7lnLBPdEwLgV4CVDNJQQd1YvidAkrGulofAs8BKFlmtJbaf9rO/+mv8gIV+ycfKGecDCP7x1R//O230MYQnzyUAz0CuQDduu2l3CmTZLRmkcgzBegKwclL5SLtYBkq0ZqhEsjDvStAvA8+sqjh/x76xPWsOgh8c+kwvjGFylhIn0PwWXwsuscS0N182+yQSIALQ8X/m/rPFX9Nq9QAJAPAxIBkYAgC+MPMHXHTu/lMogF8mARXsaQIYA+sFLwM25wDsKkBugeWYg1rPC8DMhStlNdM1A6WxW4UbRJIpd6n+/D7Odt//AL4pRxuAWCFFMQVQmcJbRSQFk5n9huIbQGegVvBTXCKFBBK1bLYdAppUv2mjJS06h4+ArLjianLvvawg8BLoipFjaQs0/+qxPL8Fvv0hjdQGOJc5ACsr0w4OYr0zMHM6KtcMAZQUZehF9coQjfIYoLMcdQcnHXFlBSYoAfyzP7RtXPv8C0kWpZn+ks6IEaF4BZTO+mtcGm/LCoD6AHb6PnP/AdxEABha7TdardYb7XYbAhMApoMNQuJBSHlmElA+Itqcn3DeS3o+QwjgH8J5x0lA2ArcbrfpdWABqyGCkltvQzb+Z8vObkciAA/crINSXXrkeQjdL+Dz2/r1ofN2AQEsHz9BXwBKQwCnxMY6KfgoTrf0EhlYYFiwsxIbxW8AnOsTpZdVAVtWBhiqO+VtEMAmYcbbNguv/+NJVXq0ZPh6L3Q4gX/VVZMjff8QfuAiryMHv5WN"
    base64 .= "bU8CpYJPA1tv48pLSHJM5xkxGKLBdhgCYMKQZT9r/eVFH7L8DP65W20b1z7znAE/6VdDb/Semcy253acnSxrdo2Blufsjh/6P43/Gfxp/A+gB/BjaCMJGAKg/YFciCwr5PMOhXZ4MpBnzT3tFGgIENJW4OJPg2Vr72Y44AUpabhCrbT4OjFcm7heyrNEQOWmPAnoKU0eb8qBKd0Yw6LDjsCxoSqxABePcs2/EZcRgS5V6Us5kk8sf7rOFVyAn5bXEoAIIMYrMEAQQGkbZLcdA8SCD3YAztqub6hXr25OdsmrvQ8/Emf2eUd4CXYLZuQhAEzPK/VQvWnYYeMo3ubjOLX8pg5Tnh3bKwGaNhAJwTv6ZjMWtTe94iueBckOSRm2987dcqvY89Qznb0gAwQzOZ2DyoOrdJ3HMehzD4A2+iEByASfTPopAbTbrdeZCMAr0IlAGDoQhZD7n4gnLTvSTsRyu3mYkrDhzsEg8xxf8ZNg8FXg9PPgnUJvwDWgTC+cUFwiBzhKSIDNdwWm+3Y8g+kc2diys5UHKBfG/2+sCXN2HhpmwW/We4U2Cowg11nvPF02m+/dWFVIr/QwA25AwffFUuI7AQocISNDCNiOfNlQJwZ55xv+BsC/fh7Hu7TMnfoC/lpz5sTZW20fp+NyXypXQevAz1Y3tdu2ndtdamciFHl+SzB8ZFKwZJi8JpiXAfDDp9bztlBZJj/LA8gQf5zkPVvGtY894cBvfw+BjYjXFQOezMKnT24V7ykg2frTPADBlR0AsN287Ne0/O12+3UO2TCA5wvkz5ALgb/UHpmX0PZRSLjxIe0ELBNA+mkwAmRmsQvBVqJegubNBe5dEQpwL6+jtFPQh473sA3QLl4hAAv49DNh1vpbmK2u6a225NYaZVPAiaIykK3SGwKQcwsmu9adXGLJL2VJfbbsVB6DDIlHNs0oOXE7gQCWHXNCPuHFzw1f8p2/xz7wPT+1nmw5uWwBo6uTvZvU7iZ5"
    base64 .= "CWGlcyu7vLwkS3lWk1blTtY+/dZCArnkIwKiI9zHIc073h3WPPx3BL8YhqQfzlAZ/czGzA7wEHAjkAE7/UCnBWFy/S342YKj+99qoVVH8Lfb7dUQWu3W6+0WEQAPAcgLaLXWMmnoXKKuMEi92CYhH1gZoPZluxWFAMyzeoPNBFB8G1B/HFQSW4tcehtQCMADEq7NpMpbCJzedJovsxHMA2p9lpRo/T+uuOIq3PCCCqQKL0rHSiyAYGtsAKhg0Jd3RIkZGHapTvM2AGCBT9Y/BxakcTPtlJd+TdiNjdETwPxd4bVJ1+IwR5RYvIFXDj0cvhGYyjXPruA2z0HPi14J7ffXZzIExWRB+SmO0oll5iPHWaLUuszzZWSkxJwIz7ZbNijBNYB/xiZvD6/f9wD2MXibad7K6UFTZ0rufAounibi+Fxf+WXgp8k6JgBcxgNXXsAv1n91q91+DY5MBq/Xdc1eAA0DZAhg/AquxnoAmQfSaDftgyngrkkA5R8GMQSASwr27T2x8CDYEjgF8MXVAc9ILm+aKDR1cZmNjjT5G/ds4DHw0n//FX/PXpRSLJVRXFXupoIKWAi0xnL68kRZ+Z5aSQVXipOyFChZncbt79os5r9Tn+YB4Hfr5q7XJ/Q88Q8lAHhVHPCw4viTca2f2mImGtmaWgufLKw+W9q5aJ6TQGqfmeUhz8fgTffkGZNMqMw0ky+A1nK4LB0CqEz5ZR/e+PTShn3C6lvvSG4/6I+bJ8Ltvk4nWK8yoOtXfa17762tzrwr8NA0K0TJDVDrXyvwEfww3n+t3W6tbLVbK9vt9qp2u/0aEYGfCGyhO5GVLx4Kfw2oPCTBUHhWCSmOCaD4uwCGAPDBrdCS4FjIWYV+B5K5b8nCAluu0yxtSqdl+XrMfVufXtv0bArn7/fJMLPqdgAygOBrb9lRMdEiykc8BATmfvZufCIGJQ4FW6oP89MxvVmH92gnoScA/SQY/rR28gZmVRuEuVvrDkBU"
    base64 .= "UDiuuvj3+H37edXG+Lv28nyJYDhOgG/Am9pjt0u7vDwPQSBOBCnyTbJL6RMx2PJy8k3tEoIzk54sc/iW44vd64dV115P+x54tQM2+hSNgdErox8Nl78DoNyYP7unW3903J/v+gO3HoAPYXWr1VrZarWWQ2i32yva7dYqjgeCkC3BOgEofzLhl/0yMLap0f6m/vslUA5s4IvfA0i/DETshxkSkzTH8eIVCAHoF4FsGnOdfRoMjzRmT/U0Gywk4TvYkgQyvicFmARbvDjOfs/WtAFIJ5Ys+Bmc1lqbANf4oowQAMcJuG3aBGRQaHqPntLJSoB4ARYcAkRRfAYjX6f3Fgh08rv1NAbuCvM/oTsA8bj6rnvD9LfBV3w34q3GDFZHUAmQiZxIDvQcOtTgtJ4IND/mpf0BMsGaSCSBHp/F5hdvyHhFMoSQ8lOd1P6Z1YYBJjNXXnKpgt96lVn/qy5l436rPwymAgkI8A3QaBigcwU83Dcbf/hlH7bka8Dyt9sA8J7V7VZ7VbvVBvAv47Ci1WqhFyAEwMuFRAC6AYjcf/U81COxx0QA+XM3MSIYZg+gSQBLlixRAlBwKgnItRGiB6wRdCbsLF0qk+7RsUQQvQbz8QNPDBLg7/U/3R8B/PD551yJrWUS4OXAx6O1/Kz0An4hAqu0FhwJ6EbRlQAM6EvBtEsmwhIBENjgHf6FR/0ytJkA2jNmhgVbfpC2O1dvV9c/rWiYo7Hgqd10LYQI50IC2dHsXaD49JJSgxRNuQ0CsGRoPCObl8gJyt8IdzCuOOs8mfBk49PsdzFIoGfpc19GT+i+saw5mNQ74COn4ZE5HYk5EKZstHHsv7ZNO/zeaMGEX6sFAAdLD4B/tdVqLeXj8narDUMBJACYAORhgxJAIhn8Mx5IPhmZ2pieX54TDWcBo0wAf/L4Fw8gTQLishwXoARgwZsXnlVWOudjTiZuprYQ0hDBlOevTXrcBMPj/+XjJuBMOf7WuyhsR7CJ"
    base64 .= "9UvgVOskyixKKkqbWUvOawlCyEPTG6W27YHJPgMqAliqS9qZ0tNHQJb97o+hBz51sHRpWDR49zAfn1XGy6YcvZYv/KRyWR76qS0iPLknrjiRjxCAvMgk95RMrEwb8mWZqhyZADjox1XwHu3YBFm9xD/TvWrkWJrw82v9Bf1p6C3OEaSNPjm4CWBuSY0svIzuCZEpIEiJAOSV37rGsTy6/G0C/so2gR+s/uJWq7Wo1epZwtcwJCACaL4MJBUy76Q5Cdte09bG81vZeK8d8B1DuN/jv1qCBMD7AMxnuTuBtDS295WjN6Br82bXlaYpeAtKFPmxAfpSnVIfEUBY8pVv6QYgnVk2yqhWSq0jK75RVmuh1OpjegNSBWeeToPGGQ9AQIkTffT136xtCiBrcWV+YJMwr2ujsPaJJ9Aizj/wM+F5mPTLniWrI8UxwKQ99LxMXBrss9FRPAAdhqh3wmVr+UZ2psy8fCAaA3iWCf6CD27X7sPzF5uGZ6oqLP75MQh+cv2NDlj9zCyeHDWoxTSufG7xDbAE2uzmK9TlQBP+uuwv7j9Y/9fbMOGHAO8BkKP17+npAfAvJCLogeHAqnYbJgZxqEDfCZBvA2LZWh0caf9/YyXA/CCI87ybOEvX6AHUnT8KSl8FxkzCpKmgbGzvKim5IZpOO8WWRzv8tOGlRnsC4NAc67kAitLTExYM2JM2AAkBqMJSSG6nVWJDAsZtT9/taxKA9So0rQAfQ3rHXuO5LgIVrX9L26Q8ba/5CCnVsWGY974PhdjqCcuOPgFXOabjd+84DQNJ2id1JgJgr0YDPYttX7rHMmFvx85DUDspje5PyMAuP8xp43hehb85KBOKVj4QtwC/31+FV779I1zQtZY/0xnf9ykkYKPHzlY/uc2NST8GGWNQXXBGolh/gqUs/5lXfsGdV+vP4F/W09MDrv8rPT09r7R6ehb19PQsh0lASMsvBNF7AIx/KZvr1CVAmg9Ilp/f/0cCyIxo"
    base64 .= "4S1ZG5gA7vT4xy8CpU+C5Znse+U+Xs7tmEPcdj8BmHsNZevuiUWDSevGc422gbKsff6FMGfDd9IXgDL32Vg9A44ECJtWAJCWoaw3QPdSHgGWjvkd8BLAMguJW4zT9tdEJvKuAJFRIgj4rPncXQeHZSedjD9nPafaiMuyQxbzbHie3vmnnY19eJ89fWiT6jPPatqLANcJRQv+5D3QS0abhJnYlg1wmzJ8bQg+OQafYYMAk3iwJwOGL0RaFGCYRsuWVXip6sYAntuyr3yDrD5/59Artb8mXSDjRcBv46ae9FPbOeB1ki/dy/6y9Xj1BRSgNPlH43eYyHuj1dMDoMZxf0+rZ1mr1bO0p2ft4p6enpdbrdYCIAIeAoD7D8MFWAGQ5UNyJhK5JI+FSQwJAD5YksjLPHs6JxkUMNTbRqDOBOAK0oJ73xxkg3gUzfIAwD7OP0yzDkpD8Y36ePy/6pqpYToqEiuqgJ+DWi9WdP0FWVVwsYxi9RMhCHgTQSRAUHr86i//nFVej+RjkPILLZA/7fajevNtwBRSXbPftgW+4TgDJ8hk1SG59lqXIQL5oUz6DFmfOFv22Uv51vLrzD6UCePwDcJMBHKXghWOAF7aarxBmN21SZiz4RZhztvfH2a/f5swZ+sdw5yd+sV5/XcL8wd/OMzfbd8w78MHhHn7fizM/8gnAyzRztv342H+Ph8LC/Y+ILyy10cwzZx+w8LCr3wj1mt7aNyP3zF074GYczI+7BkwATRekjEWP/9FXwSaAzdP9in45X91/clLF+sPu/5ardd7ehDYsuQHlh/AD64/gH9+q9V6uYXEYMf/ZP1pYMGUQ+OM9DNj7J1kE5QUGrggPDTjxSB3XAXoTACucK6UrHuqyHYOpJNfotGhQaGxlK9Dg32w+c15tv8fgmwA+s1xaQMQA0eUXNxOBIcSQAKMTH6pJZb8fE9IIbnKJq1Yd7XyEp/SWU8E7qfxtQwnmu/fk/tvXW36tPh03KfA"
    base64 .= "JKUEZb0QQwqGDKgsrhct+Ca4XAq77OiXgcQ6rx9mr7dZmPfurcLcvkPDgo8eFBZ/+eth+c9+GVaMOCOs+u0l4bWp0+Lrd98b1z7ySOx57rnYmjsPl2DrFctjeH11DK0eBCZ9soSWLGXpEn+N1wR+cR1Tthn82sfOslnyz95gJWUvuPhuvJ9ca3X7k/edJv3oPIvDPyCAFrnwMP6X9f4VPT09y8Dyt3rQ4gv454MnAPfcBKC4/1i5EhB7JuTm26FLeh2YmcyQYY4PkY8cAaMdPQD8ZSB+HVgm7Dpa30ZI6ZxbLwLvWFZ6bwDu57OWDetu6vD3VElorijM/+incAOQEoC1pAJGC5gMGAIyGyyRJGsuwBSrqeN0C3L1IhLoLMAxTmbUHVlofUw8klY+XSYf9IQ0MHmW2iFtzCfbyKLDmjq45wR0/E5Ad58w5/3bhLm77R0WfulwfMdg5cW/i6tvuyOu+cc/YnvhwhB61mbg5aB/NtLexDkZusbf4WMqwCD3JADopQ6vM7l1a+qA9Qqyj3uIm2/IwJGCATmb/YZHINFknhm0OPmH7j+5/mD5YdIPLP/8dqs1p0VhbqvVngtkwAQAcwWGANj4c13q/ks7zS5AuylIvwNYMoReJmyMmQCaLwOtWLHiHe12mz4JloOYMuuuvcSy6Z7pIDvrn4Rsyss7tUgejs25Q5tt4ZDukYVpLV4c5rx3W/pgpgBRwWsAKOA2llzGtO4+u+lSjiUA8RySRUer7+cFjPW3b/lJudk8BRFA+kVgJRhptxBLIihsAwNc241jcrDq5KqTu/62OGfz98Y5g3YPC7/0tbDs1OFh5aTJ4Y1HHwutJYvRqHhw84UAVl48on7FvoeVl1wJ/bxRaH7WStPJOekWxsnHOXN9yPqa4mwd4gUI+DPAe/dZ19VpCGAm3hT0su6v1j+Nz9n9x008+LIPLvu12+L2v9xut2e12+2ZrVZrFpAAvGnLHgBMAuI2YP4ysJ39E/bJ"
    base64 .= "2pyIIHktQgAqO5GBw661/nDsSAD+m4A0Pi8s3XGhnp1tZZapCaxwztdcLjUy78xSKNXTDCkN6OrqP8EXgDbSDUA5iBIRpGu1zLwcx9tujUeQA9fsELSEYYKslydSIIIh8PJauhKCBb+SE47PlRC03UxU2q60Cw8Ijz78IYB/W5j7rn8J8/fcLyz65nfi8jPPiqvvuDO2Zs3Cn7pyAFcLjTtsQZ6Z+91GYPEeGLxh+yABuYMlsmBkxZW+bVjylD5dG0PQTJ90TfMa669f9nFDAg1ECAnw5phG5jIckM/2CQHQ2j+4/u1Wa0mrBUt+rfl1Xc9ot9sQgADmMfjhHqwOQB4YNjAB8DsAMvknbr4lKz1PbebPlyf5OLkgTs192KnLqwDNdwFWrFiRfh04Y9WSwPNgrTFeOxZqhFK8IRokDZcmq8Mojn/pA/R42Vnn4EwzzazrRz2MZTQEILPsCDYEPn9myhJEArSumZtNM+piK4BpX38Cc5oTSASQgx7PpW0ZAVB9Fui0+QZWNzYwk3HdYfam7w7zB+8Rln7ju2Hl2eeG1++5N7RefrlXVx0Aix6cgF33gIishagNGaDsebnJEITtB5OuCTh2XYlpcq/Bll0MpXowLicqP/73BCBAw3MNbP3FI1e/X/DPFGE9ANzNhx4AAFsIAMb9c9vt9hwYCrRarYU9PbgJ6NVWq0e3APMKAJXnCMCu93viyicxk4dN/ecMtrtmA9/8JBh4ANknwQqCluU9rKzUCYU8mleX/cqNy1cKOgRJb+pJw462bgBa8NVv0g7AbGY9jfFzS61uN331R3/II//+H6Uz1l6X3ATY1rNI+WSeIE3KuXqJfFIgEtAlOiAl2N03G2fiYRYelspgcnPjMH+bncPCz34hLDvl9PDaTTeHnhkzwCpYrCegdxojZtbby9v0iflFYZE7yt7oA+lEBmiZqKJAgwcEP43+aTahoUtZG7h8qzuygczoi74KS3kIHPiz33YoYIFk"
    base64 .= "gKbLbcbyM+gF/HQLrb8s28nmH3njDyYAcQgAJICz/z24/g+EgFuAaZjQgteA0foDASQ+0WFHNkEJ5yS/DoTGAZc7BRf26LDCQ4AmAdjfBsQZfs3YO7BtRWqlefzXUbE4lDyFzC3kcq2i5XXmSgAaVbdaYeaAPeh7+WhVCbhpUiyBWIhBgCjH7Ke8ePyeWXoBOwX80U+Ooy29SgoMbrbstP6ewK6ElI3hsc1xdrVJnFmtF2dVFX3wcv3N47z+Q8PiI74VVkw4O77x0F9jezn+GKhaeA92tLCFffPew5J+8l6X9h+8b2/vdSADnuUv8Y8P2V9PD5VdWjFKRJP3dSOwrkCj1WI6txlBblxq+sIv36P5AGPuEexMAuoZsOXXL/7g9l9+8Wdlq6cHgA6WHuYBcPsvWv4e3P23Al4FbrV63AtAZu2f6uY20RJgNiQwpEZtzglB5gQSGSejLb+GxASQNgIZD2DTUNczZRUgCdeAU5TEg9F0gI3LSMQrGJ97S5LKsvU3FTPLIy5sjGHtS9PDzI3ehWvXMnZHsJmZ++Rye0tsLLW8hkvBWHvjpptXdbkO9Rw82RC46bNjfM7kIwSwCZKWTNbNWW/zOH/Q7vHVH/w4rrrs8rjmyadi3bNWQYNAlwAyeBNXHAm54FqXXPj0Obc8TQHg/i+02nV8deXa+NLc18Kjz70a7nj4lXDVnXPCBVOmh1MveSb8YuKT4cjRT4av/Mej8aCf3xcP+sX9ccaC17FsfLVX2mvrN8+QxVmdS4ZCwSFj/8xlFkDxXIYBkHH53RwAEYPM1+m3/vGdf/y+X8/qnp4e2Pv/KpMAuPrLcDOQgh+t/2v0JSAiAP6GgNaRzfJnbWMrL+13xKZeAJ1nfZcF+Sx4aQiwdOnS7NeBZUa1tNnHFtiIc/es9SkRQJE4HHmgxeJzmxc6XNvHvwD02rTrw4s4EUbWNQFMrK244G7jjVppstTN3/VL5IDlps9VCwFgmNkFO+z6xJm0"
    base64 .= "007LtWmgTpignFVthNYdAI+v8G7fN7xyxDfDqj9cGtb+85/wg6Y5usxe+DRebspe78mYMIsHzyx5B5xWlYl+Qqgz0FutOi5Y8kZ87Pll8foH58fzr5sRj73g6fiN4Y+Hg37x5zDwG3eHD37httDnEzeH7v2uC9Wek0M17JpQDbomVAMmhWrgtXAeq8HXxGqnK+Ipf3gay/Wkkz2PnBud8GkyHaJzA3g7JyDutT83vj4Nx5kE+CiDdbLa8q1//eAH7/1fDrP8cN7Twl2BQA7w+a9VrR4c+8v2X3kBiIb/6miYzT8YcrdfCc3EKfAZ/EVjao6NVQA3BDCfBCPgljbqqBdQAG8jdLpvQNy4lwWbP38YzCtKzOP/V48/BcfIOi5XF18sMoE/G4dLWnkhR8AvgS298wqSO68gt2SARID3dY0fieFt+CVb/JT1uz4QF3ziX+PyM8bGNx56OLZXv5YhD617L8OoNxtiKQF0cJ0LowcNK17ric/OXBFv++sr8fxps+Ivzn46fvbov8SB37g3vPvTd4b1PnJjqPaYFKshAOZrYzV4SqiGTQnV7lNDtde0UO1zfaj2hXBdqPYzR8j3kWmxGnhZPPz0R+hBsZ2u7W+mG5bYyvcy8OSv0RLgxd4zwBPgZQqQvQCenEPTTxN36L7L+F9e/ZVNQCvW9vS81tPT80arB38MBNPwS0JIADj+588Hu3pt+zp/ryDtAdBzJotMDnbOTgLgO9qNQPbXgZUApDMcwK0FV2IozNhLh+jRWitJa8v2Rxs4LpuZ5vjMJWRVWvCpL+jv3jEo9cUeBSqDXsf8hgDoCzy8Pz6RRTYc4F2CzsLbctOsPf4YSbUeb599W5y3U/+45Hs/iKunTout+fMyWyvow+d1wyY55qCn9feGzMyMvbj9naz6mrXt+MLsleHWh14JZ10zI3x71ONhvx/9KWx9yG1xw49eH6sPXxur3a6N1dApsdptSqz2mBaqvQHQAOTrI4QuPML1"
    base64 .= "DaHaT44QGPj7TuNwXej6yPWhGnp13PWrt0QgGfjTPpShnQtFovMEYPQpc5XdBJpxsTMCACwC4nK3X8f+6gHA3v/04Q98nx++8QcEAKCXbwCsbvXgrwDxLwEhCYA3gJ8AkwlAJQDyOrh9AnIaqtBzGKBb8CfvJsemk48NbOCbOwGRANq8FVgmXIz1JzccziVIoXlFjcpTp+RxvYGe4z2x2Jcc/HgWd46tXBnmbLVLmI771nVMrp6AkkDm9qd76JrrsAHAzEt/3UwU6A3wffUWkoeh5eCe+7eRJ1JtEOb3Gxpe/fXR8Y177on16tUKPgQ7L8X55+916KWhmQ/kTDPszb8Vq3viYy8si1ffOTuecNGz8fPHPBR3/ertceOP3RiqPaeFashUCrtPCdWHp8Zq3+sQ4NX+APDrYrXfdQz2GxDkdE73uhDwGEdHAD8MARj4SAaQZq8poc8BU+Lfn1+GbSJLnw9V3lIwukCeapafgGHG/jKxZpbUlAEEgmKJlQDy8blwAP60N4NbhgAIbvnWf6unBwGe/vB6LR95FUHwj/WYiT4ZllCcce9pqdKO93kJMBsidZIjx9MQoEAAuBXYvgvg3H9cxuNzqjC5lt7iZ5W6cWgpFPMVzj0h2AC69Pojj/Js/ya6dVaBaVz9xj1DAHZeIL/m14mRVHQCMKXBe0A8MInXFebs0Dcs+fmvcVNSvdZN3pUsmgvZvgezIYf6BGa65b668dnfG2vb8ekZK+O1986Lx1/4TPzXXz0Utjn0jrgegHm3a2I15NpYDbs2VntOidW+BGiy4hLEsgPoAfzTYrXvNDruR2Qg4Kfr6xH0BHyy/ngNwwAkhhtDte/NoRo2Nf7h9jnYRn2+JoBzWTQMASu9GAMd6ujHQGkSMO1YVCIQsBn8Gy7IrX5GBDIo4DcA8Qc/6ZPf+iMf8n0/Gijg/23Y65OTgS79IwFwzcniq7ei1p03/JhnEHJzm7HM8+u1P+c5gCYB0BDA/Dy4"
    base64 .= "gN4X4rblNsD7JsEu9ahb6zufr73bn7GdCzhuveRSfDMt285bCPIxTxr/y6oA7QNI6ezbeFBe+olsCvQjFnNwQw69HTf/vVuFpd/6Xnj9lltD/dprCkYPegXzW7LyJGMMsoO+APgFi9+Id/1tYTjj8hfCoSc+HHY9/I644UdviNXukxnsU2hsvh9acGPZAegCeiEBduHxmgHuwa8kMC12aXzyArqwDAA/nHOZg66OPxr/T2yv6BiAX3+9t1Pw+sGB9CfphOiHsY4ZmOw1n/MP77JHIDA3wwAlAYF/G2fuAdUQ1vCsPrv2PTA8IMTTjAEbe0E+/f4f/eEWACgzB7xMAvI1PItduswIgO53lA8FuZcIIJa+Cow/DiovAxlrj0IuzQnAUZRagCyVmnQNsnAuixCCrFPmKwAmHXe2LQtnjjEPAiIs+cFR/NPXaW0/9wBkN53+0Cft+qOdf+mrPOwdUDkpP30Mg37BRnbhzVmvT1z0sYPi6osvifXLLysgCfR+/sOPZ5ukAAFkIDLCSXkH+FY74ATd1XfMjrCs9pEf/Sm8+99uC9UeU0M1aHKohkyh832staZg3fZk5ekobjy590IEqYwuHgJgHrwWUpgGccnSYxnsCaAHcF2oBv4x7vuju+KaFj2L788kI9YbMx+Q9MH1P8tUZIb30vZ1cpv5SC62fFNP4sUrEAKgYQANB5gQ5DqRglkO1KEAWX4a2stGIfOnpj+9+ZcGHq6NyRtI+xbI3gv4s/E/DwMQiw6PpdBYBrQEoC8DOWHbQjOQm86Qc2RhnpgiD4Listc1GfCZm+uDlF96GBeHEKnrMHe3/XC3nHXrFfxivXUCjyb1BPhzsk9w82Qe5qVy4LuCc7FMWqefv/WOYfmxx8W1Tzyh8PSWvhRQsc2LMiVCMMVhAMA/PXNF/N1Ns+O3Rz4eB33r7rjxx6+P1bBJsRp0Lc2+fxjG2zL+lkk4Bi9Yb7Tg6KobMhA3ngCdQG1dewY+B8mH"
    base64 .= "5xgSAQhpkPVnDwKOe0wO231hWpzxsnhFMpwp9G0hNNKxEfF7BSQdH5O11Bl1JgGNT1aVQSiDgGw4IMMAvK+b9wjZvCdAx/wMdk2gjAG7/hIxcLkt2uzD7Ujv/yeLb8HuJzeF4NjjMYZS5NKULw8BOn4RiF8HzlnXd4AF/JvHQ15gKAau70wTLIv7Y7KIzXyAkp7Zs8PMPu/FDUCy0y5f908bf+w37fhHP60HkGb71YvYENz8OKe7T1z48QPDqj9eFmAXXgJ95x+l9MG3n7Yv+Um7EJ+bszJeesus8N1RT4SB37w3bvCxG2I1bDLNxu81lUC6P7jydtwuwOcgwM8IwLvwCeQCZiUIIQA5N6TgyYGW+IR8yPWnIcRN6JF8fyz9fp9Ydj+JWwzW81RvNH38QwxMQa4KFJ1EawSzKxDTp5UBGQawQ6Dg17mA7IUg/CIQftZLKSBzANRbMB4A7TIUyy/t0GU/3b6cyCl5Aur6e0+An72J1yRP3QhUHALAKgC/C0AZ7Bi86Y51uGbAd2SiXhqXBU8IHGeJQM7hb+VNt+A77mCpyepLyCf0/DftcJlPQK8vAuGOvQifs4KZ/Lnv/1BcdtS/xzWP/F2sPY7Ebfv9fAW10X3MQuL1K3fpb9Grb8SbH5wff3n2P+Oe3/8TWfih19Cs/J52Rv4GE66PXfvfgGN4db0dAaBFVwKYFrs6EQHcQ5DzkCADtyWJEhGg14BtEALAyUCZU9j3hrDh3lPizX9egM9qvZ8kH9O/OslnZSm6UAA96ofIFsuzllFBJed2jkBn1sUb0OVB+l8nA/FG5hXAFY3rOQDGjXeAKfiI9/kLwuwMqJdhvAAiIt2kZIcrOLGZnkGCkKLVOThm+DPn6AGUCMCuAjQmpxwTl8gAznH8bvJJR1lvQu5lnWfiPKF0DqAk6RPgy04ZieP/7BPgsgcgA3wCvqalCT6aC6g2wf33L4HFH7hbXDHxnFgvWkSoF4svz+fapJN7XsHZ"
    base64 .= "YnnQPzNrVTx7yoz4uWMfiu//7E2x2u3qWA2eFKs9pkQcvwMQEeRpzJ4FuJe58cZ1B8JwHkAG5gaI3XBAZ/894MHdb8ZRmUJCsiIgy4FTYzXs6vgvn74+Lli8hmRp5IWysrphCQDmUfC8g14Y3Sz0hwXKW/AGCHx8ntx//cuGBPKnM31pgg//hDjwNr89SDeIVYgAMmufeyTQFtjDwJZe58nc24CZ96PYbHyDk84bBOA2AuFXgVOBOeAVoFKwP5pAndH0BPTaNc6SCs0Od3L7DdsD2zGsXvn0oTQp13jVVmb5DSnwuU7qoRfQB3fozenaKC7+1KfjqmnTYuihrbgCel0GLXwkNR/Lc3Cu/eo17fjnfyyJJ13yXNznR/fHDT9xU6yGTqbluL3BrU+gT+P0dJ7Az+Dcn91zd0+BKlYdyMAAlcjBAVjLsfHG9Tf3U30mDZYtgMeJP6xDJwr3vw53DH76Nw+rPDrtY0A9M7JWAvB6hnH5tehOul+2/J0IwA0NBOzJ+kscuwbq4gsPJPdfxw/pLycIdjCcZTdDAQK+Al2fCc/N7skSJjM5JBk1hgC9bQXO3FouzLscCN7S8hynk70EFvi+jLyx+TAAjkI8nuHRsoIirV4dZ2/bDzfdeEufEYB+Y59m9+eiF0A/PDF7oy3i4m9+N659+G9JQXlSr8GmjhgpiDcigf5Wv9GOd/99Ufz38f+IO3759ljtPSVWQ6+N1R7GrReri2AzE3IANl6qEzLI1uZ5bM5jcHOPj1wephFgozfgQG7G+Nbt1zisl8viurP05hq3+WrZ4hkwqR0AhDctnnzJc0wArj+lvx2Z6m//gS5hPzjdkX7hPnK62HhrToBmr2U4kAAoQwIkA7b89OaeDgsUyTmydYCQzxc0hgfMAPpiEh2NF8AhTfLB88gke5JDYxndyNIbqsYqgCWAEEJ6HVgrLARrsW2cAlfAL5V3aKAJSgqmwcr8rm4EILcN/t544h9x5now1t9E"
    base64 .= "AS9LebAjMCME/ZHNjXH9fv7m7w5Lf3JU6HmaX0oR4Jt2qWLJNyuNsqWZ+wT619e04+0PvxJ/MvbvDPppBHrYdAPAMG69dcvVvZbxN1p5IQAK3iPQJTk5CiCFCIQYDLDxPJsLsPfBdU8rBol00jHVn+oVb4DymGdQr4bnLaDeoZNwgxLK23tOdlhg5gdsPzRD0h2fzn88oxMhpPfwmQjMbDyPzzPw67lDNf3xJB8ThySxR/IOmAAKZMTzEQUCgGciDGRDdScbwaVgSORC+wBi83Vg/mGQWbIPoMQeGbMWLbI0KuXLLGepA0txmj6dew9DlAP+Vvzxigjfm0+7/Jpf1VWXn97AC7M3f3dY9rNfhNZL0xG5CHw/hse6DAGY+zgTbV6Phfi/PrU0/ua8p+Iuh99DM/WDro7VHtcSUHDGHoIDrwAHyUCsP7nuFnyJAFI8pjfgVNLg8rMgwFfSyecEiARkCc9adFM+W/JURyKBjHAMCeizcRr0EPaYHN910A3xxfm0Ldr3u4RMiUsB+yV5maWhAvcdgUstuhsGOMubluOEBNIyoQBXvQEeEhhg21MNPBbAZUQTB3/J22gQE08Q8nMKrvC6hBurt4X7QgDF7wHEGPvU5nsADaGbSrMKDDjEVdc0byF4cKU4Zi2JE4Xg9JIP/pb8/DcRPwGevbJLE300DADXn9bw5220eXz1pz+LPS+9RBaIge8tkWwywq22/K663LN/z89eFUde/mLc7bv3xGpveCtucqw+DKCB2fkEaALfDWT5nVXPgwGWIQEBHQHTghLLJeAqmXA5WpeA0ADdkgGSxw2ha/+0nJgTia3TgtkSDBGQ1EN1MZF50jgA9jBMjrt/70/oLfVGAihv6A9v2dU45HqYkXgKBuyWABwJyFCArXIaFhgCIMi7wCUz+GXIYIYKHCezCEgHhgB46U8+UGIIydSv82olcGtwuMyOvRNA/j2AjHF8Jb1UKMDvOC7h0InFEOh2csPnwXiO"
    base64 .= "YxDO2++TEbYA0+e30mu/MLk3FwkBvoa7flh82OGh559PKngR+Fi2Ibf8PXmz1z5Z+1dX9sQ/3jIrfurnD8SND7guVkMmpzG9AEpAogSAm2XUFRbLLkBKZMEA0m26CWTiISQQ2jS4+84QhgeuuOp52pSHwE9EkpNGXpaz+PKMcj/zQlxAz4LzwKTggCvj9854jITqhwIc8PclZHjJcdBn9LsTTn+MLtqhaWZVSx5APvtv0sk1TwxmljsNAyzgG+clMjDlyCSgAh1dfgF/ak/yhhmTDj+Z4XWyQl3muDdZBUg/DooWWPZr+9ABvHLPNqLhCTCT2/hGmlLQ+szqAKwpL1oUZ73rQxF+RRZ+KEN+bw4IAD6JDeB/Zc+9w+t33q0Ilu9eZHXr7xQK+NMQQ/7gIxg/n/DPuNUXbqX34CHApB5bOQW0rL1nLrYBCVrEBGwLOAFddi8jFQtmAWEKnQgg1ZnnwbQ8J5HyCZC5jMLQQt1822Ytw7Y/kWBGiDgZORU/DHL+dbO4Xwr64PRJjkUCMCH1q6YhK6sA5x/WwC22CnBDBGYYYDwCXgYoWPecECTOAD0Rg+Sl9FlddgMQDf+VsMwemwIuWE4S3LOrTNgDaBLAsmXL0vcArDCxkCbTyLl10xuN8ueFMvDa5/chIxPOy+PvN+77U5xdbYA/w4UEAD9ljd/Gr8KcLd4bVo4bH0KL3UxWstIuNGv1af89/b32eiteduus+ImjHojr7X8jvVgjk3kCRDOe9lYfx7webAaABBABawKZBzbFGc9BCYCPOMfgy7UW3L7805kobFw2aahLhSkdDSeM1S8RiSsnkw2c7zUtbLj3tfGhp5bmJGA9goIiEynI/ZSuaEzS8CHzAsS661Hj+WiW42TDEC8EZh6AxvF58hIY9IkBEkkYAsg3LKFHoG2X+Q14RrH66etJTWx5osRn53tCAHUnAmhbAsDKTEUG7CTMVHknxvEhc8s4rY7tfTBjvoww5JwJYPlZ"
    base64 .= "59D6Pb68A1afXsldfPCXQs9L0xX4SWjN8T7VkU/qzXp5dRz+xxfizl+9iyw9rNfDJB4ATSbJ3FEm1xIhmE0zCn4LXLGkHnwOoAhcAjjGqXVmADrASfDl4byE7iCU9Cmk9KmNeJ0RG8czAemz8/NZktFy+P0E/kYAewA4ZKKdg8OuDdscfGd4eSltEmoottcrf91L0Dmksj4RsN2QIK3DW8usy4Ri3xPI9X+JE1efgJ95B+acPYQS4eiSXwo2Lj1T9rwW/G7+TOLZA+j4STCeAxAASuF5RSpMA+KsIZ1CpwZz8OxtO43SSzr9BFh85Yjv0q49WNeHr+e+4z1x5YUXK5Dthgl1+3FeL43xaWsu/T3+wvL4o3FPxC0+dRNN6O0Fli9Z1wRMD3wBiVg3s7VWLTwdCVg5oBqg5zrknoKbgZcAL4E+0CGgbYIf0ygBZM9j5iRy4pD6oV6YH3BjfG0LtyfzbhIRyduFssKQdicCAVwfqv3hVeEp4aBfPKQMrP2uewA66E4v8VafUEd92rTCw8BXd5tBSUMC/gGONBQgwGbAJ0KgV3yFAPC+kACeMykYkkjDDTM8UUxRe2GXZAMLvYSivCgEwPe6EP7UIACYAwjsAegaIwBHgS7BDwNsBSlNFrQMAXUzPnuLzj1sNgEkbjpuJ23H+YP3ghWA+HxVxcX7HBBbz/ImEzeznMb8aZLP/j345JL45ZP+Ft8GCgtu/j6yBp8ASMCQV2XF/WdQqPVny595BjZNAr9ei+XMxulcNk7K0ax9IgzbnuRFZOULEKVMBrmcN8HOZYo1V3Lg+/p2X/4M1I6cAOQZsHxTHj2zWX7Etxf52wH4vYBrwzEXPYtdSx6bm6fh0DA4rB9FxRcdk3i9TrpLupZ24CUgCtiZDNQj0N2CdiyvY/5sXsANByRO8tEbgVI+ewFBhgEWB8Yjz4xzGho0nr1pRJEAsg+CGALYwu8ETMfUmAyY/L34DNTYQcZDMA3TvBzX6LDC"
    base64 .= "A6Qy82v4WzNzVpyzAWzsqeKSXx2btu6aWU9gAio7BahX/v70j6Xx88c9QmCDb97B0buxqLQCEn7xBo9W0QuTfhn4ZWsuDAvMSzoCHCUAKA+9jlQPfGcPAWPAo+CXa1OvgpeHLLL8aIFuQopLZUm8HdN37W+WB5kEUn4ZFiSZpPkBW748g3w5iN8ehO8HACEMuSZMunsusrN6aerBNYebcu31Q/XPxcn4OjNiFAywzRAgWw7MyUCGBOIByLAgIwXj+idyoDTsLaQhCC9Bpk1I3A59loQ/MtAsA5WT3MtlATKCfDDXwPi+o0kA9DIQDQGM6+8Ly4RZAGyaI3ATOdJA0zHUIamRDUIw97g8dZHgb/kfL48vrb9RfP2yq/AaYnEsb+rGo3xK2wD//ieWxC8c91ewQrHaHaz9DbHrAAFMUuqk6OLOgiLfyGvmOK5N6QT0YlmVBOBalgKFLPhcyoZlMSET3ON/U+ja/+YAR3qzL42fqTzXrsxym3bYJcfMRYd4uZfqtVY8JwmuS8hGrHtjDiInFktQWbvta8M27D4lbPHx68MzM1cyCSTvUPXDGw+jT1a/GsHEWyIwHka2HJiRAgOT5gzyCcN23SJvIFEAk4I6+zwSEPDjdwDkLxELTgia4YbuEuT2WIDzc5YwqM9q5QJeRVs9gNsaBMBzALwRSISVW3Yb/EwlEUIuWJ+nCPBSJ/K1JR8lE/4OGlyvvuiS+Mad9yGgQVskP7r58NEJtvj276kZK+JXT34kVnvBnvxrSGkPoLFxAouxptnylQQmAX79VTfhuHQEECojEUMCbSIMelkGgY/eALTlZtqUAx/rxC/r0oc1aSKNvQ1THrbbgs3Ek3fB438LVIxjwmBySzP5srTJZVsiUFKTe1xPls7I0RKGxFN9Zl6APQB45iHXhoFH3BNWv0HLMdSvoAdGd1hP8D0Ub2jkfgddsmmsIWMdVsur3oBszMFj7h2kc0sBcpbOGflMGPnWY1oFSHXp"
    base64 .= "+r9flqT7zedwuPH3bBrGd3MVAH4ZqK7r6UIA1jo3wWzA78f8Jq0wVTN/nlaIwXaGlmGveaZeXHxZ3qP5APOVHZ74A6WRDTzwYxY/n/hk3PgT8GENePPOj4MZAOy2WsASmMVq8952UFSYvAIvAF3jTLFT2UoAsiIgFtKXaQngJix3w49PDdseeht9a58/sEmW05CKsfw2Pt1L7UmbkJrzAXTObbNzEdImRwBapiG6jAAs8DGPDIUMUekwgM95TgDnAwZeG752ymPJCzCKTxYbAJ4PAayHYPWrqE/W8ludtWDzQ4Je5gj4yNaf6CAP+L8pO+XX8pRkuA2GjJIXUMBRJpfeyQA9gLpuTgKyB4DvAgiosx9cfEvBANoED+reOsjH+x2FQgDo6tsPc8g4kb/OI+7+mlYdx131Qnzvv95As/r7gat/Y3L11Urb4CbUJF7IAJWaP3axPw0HFBwCbikb88jYP98so/MBCjR02YlY9r4mfOiL08Jjz68IH/zC3aHaE4YbN4Yu+IKvkIa2EeqW4QWTAM8XEAEkkgDwJxKS5UB73y5NJgDrs6tshOToWUg+ngDgmif4Gmn560H6FSH5iAmTHJBBv0lh5GUvEAl4HSnoitenTlbfp8O0GodGKLP2yRWXOBkSJDDz6gD9k6U+MxDgo1p9CTTxx+A2cwEG8OoBkFE22KFhQuPZJa40UdgrAQT9cVBiVwF0mXXYYrOgc5DbzQq2QaaRvjzZyWTB/yZkwnMCaUaXyAEdAgg33D8/Dv7G3fRSDmzeYSXMFFWUtTCJpyRgCIDALdatRAA56MRiUlwZWHmZPCE27Orw8X+/D59jyp/mh2rwNaHaewoBxLxnn5GXAlUmHFOc1u/mOFLdpm2GOGi4kzYeUV3WwsO9BHAtB4mOSZJXTdIzQqChU3r5iFcE0nwHDn+6d5sS7vwbfZAl0xenO52ALfe9HjVCDiBnfdlaWw9A02g8gV4m/swwwPxLZQmJZB6FJR1L"
    base64 .= "BumNQAGyEED23HyEZ82wZs6JAMw+APnjtwH1dWDJSJklQDxvEeZCUxohAhFqSp+IxHRQp86ywacx13bcJ+cC/BfmrgpfOuFvuMEEgyqidT/FlU1Knu4Zl13dWw8mArjOBQigZPycBbGuTdDrNX/cA8fFMME4eGo47uLnhMzil0/8c6z6XcaAu9595YetvQO8vSZQ22GAbQ8D18qG8yjQ7Wu+VlY2v4DcLGnm7xgkuaVyIdCnxK0XoD8mstu14f2fviXOfPn13kmgoCMN/ektyJCX8ihQcyvMY3RPDkwAAnwN6gkkUkhDgLSykA0zOGAdxhNotJdDbnjTs9B5c6KQJwGLXwV+R13TZ8Fziy4ATkD2FcsETZoA5HjXIGv1xXOQ64yhC+ltfB5ojA9/rbqOY654Prz9EzeHajB+A5/HlKSkmVJbiy+KLfEyJkcQ2fF7AheBVtbvwRMQhYdrAUUCiBJEVkaqS84RKDABOGxqmMzLYcABryx9I271xdtjtSe/Viyf/DLDCyIq0w4HUGoHT3TqUqcFpPFY2NWXMineDmsMUXAZ9hl1MlPqdjseU9uEAMySoM4N8HzA4Mnhw0feF9f20JyO1Stv2b3XKC8TNXSopEuid+RqG1ddQJ/A68mArXU2/pd/xAX5jL4tW2f8ZblRCUbqTtjyP/yhHoF7lqZXTnLhOb4mAaxcufJdoa5f0UlAA/pO7kReATewMCNrvQQr5E5pGwRQeEAZ88sk30NPvxo//L17YjVwUqj2BkDy8pm4mBn486CKjunyGXYiBEMQZsJOFRgnA0X5cxJIll0IRUjHkooQwbTYDfn2vSG8bd8p4YkXXmWrR5OdNz20OFZ73EhLl4YA1AMwQBOQpTp4ck8m+DIrnZ5FiYTzKoDlvpFZkwTy6wbJKEmY8iSfEIDdHKSEMDVW/a6IPxxNbw6S3pDu5F6l0bWCzhgLn93X36QwQ9rcGif3X4CbXPg0H4CegoDfDgXo3Fh4Qyxu"
    base64 .= "OCDEko7icbNh5XbjXFgJHwZf/vkhkAdQIADwANrtthKAVELnaYbeE0Czog5EUJp1beTtJeCMb/rxA53k62nHEy96Mr4N3sXHZT2YQb/JKBBvXkFlzcfMaDnVlTaTZo4wCPgewCbOrJ8LCSQCEAAkNz8pvUzmpdUAvN5jUtzmi9fFVa/Tj2fStAb9HTnqUQRDAoebu4A6LQiFGCRwe7CddsOTgN7LwJKG5hePwG5MsvVJ/XYy1RJNkwzstwTJ60p9hu8N7AMfWLkmXHyDeXPQzk01dMkAvIOHae/bI5JByu+Am47y2m5GFjwZqJt/2AMgQKd5AyIROhcCoI9/Wg8A5wewHYSztGIgZJU9syW+AilA4CHA7R7/tAogvwxkhOcLkSU4L8Q3vbZl+Hib3qTRjjNlQcfI3xMvLo97fOfeWPW/MlZ7TWbFA4VKriQpYD5hhkoOE2k4mSZK5u5nim2UVxXajvcTKBQEBihCFFpeNsfArr8o+r5TYjX48vipX9yrzykrH+DtvLpyTdzukJvxp75ws5AFP5dr25nay9ZeLH+229ECMRGGAp33EdBeAvtchUlI+0Ugfr4EfJabeCm6O5Hbx/lI/iwT7hssf6/rwsb7XRf+9gx5RqQf9C6Hghh/jUl0KtcvAQ2ktYbLu9VJL9WbYIss4/V89p6BmgPa/slkn3oShjh4aCDLgfmSIKYXMtMhBKcx7XQY6YA9MwQofRAEVwEarwN7K++vfeUo6DdpiB5l5r/A0pJXO5Z/TQauAQjnTpsZ+xxwc6iG0li/C8DDyp8sk3wA04yVFeww0eStaLI8MhRQZRdisIpsQQ/nqvgSL8pNYNH22cB1kbIDAVwbq4FXxF+f+5TAP5Mj/MFHRqs9of3g6UC9tt1CNuJZpLZLm5QMDPj1HNMZUhCiMEMHC1ypM5NDdp0TBLUjySdrS7ZHQOQBAc4hz42hGjolbHfwHXHRMvaOzKvdpCvWWBTmkQqBQZ7FJRIhfU+b"
    base64 .= "dRKYCaiJAATMuadggZ4AbtMJcdjyEOjiDTSGIAUCkHbLc7tnEh1iD6D5LoBdBaBMkEEKaIyrsNH8MyUqKNuQ0iSET9Px2sdjh6QXeM647IVY9YVlMV5Hxp+gnppZbrtOrlbIWJX03XrexCPr22YCUBQ4A6yAWgFl471CJ8WXPJpWCYW/oY+z4OwFDL0i/vHW/CMZVg7w9+/nPBWqAZOBwNyKAD+7fQYjl7yNspU5JwMFKwTj/qvXYOMK1xnwMS7JrymPvO7kUYjlFxLnJUIggQHXhE//+i9KkKCfjSGnl5vTq0w3C/pG28dp7E1p6Fqts1hqc00ATyRg3PVi+nzcX06jJJCtFiRc6vOUnsNils+ZAIqvA2/WtvsAnJAsAYC0paHecmtjuEMaJFBqaCkUxjgy4feRnzxA6+I0ZuTfoAcCkHE8T6qpJcmX9MQSE1hQucw37ZPL2gC9AZWCi+97RU7kkyu9BRjVK2NfWQOHeYnJ8eFnluCz4oan7AMmJIPVa+rQ96t3BfxOgZCAeBi2TpVBel5sqzwzgpzblX3HUAI/j24YkvwiF08QUpYchQBcuU5u+Q5BS97yOwZmpyDIqf+kcNxFz9AmIbskjF97KutTSe8EOCU91jSaTwmBJ/yMtfaWX4YLPGTIwO1B78EvP2suBCDEYgmgFwLLcGvm7+CaDXzTA4DXgdtt+iQYgV0KlwrySjJhmZczRKAKXt84G1foEB9nOxf+lr/WCh84+O5QfTgHPwEngd0DPVcuQwhJqXljCqUhhRVCYeWXGX1eAehEFBoKyp7AAXE0BNENMRA+PCW877M3hSXLe1C5M9mZMS38PfiPxXG9D0+hz47zJ7Yyq6rbbwtyQNDZ9xh4j4C0j9OpLLPnNUTnnkuBboHt6qbyOI+ULd8bwDocAUCQvQG4PwB2Sl4Xqt2mhOsfeCWTU6Z3Rpca4C4YmBw49p6JV93FMtOY3uwWTHMBfM8DH0GfznX4kOs+EYP1LhJR"
    base64 .= "dNic13wWmw5k8GYEgD8N1miMnufjUev+q4tlwV04f1OPgM8F+J4A/vrUq6HaB16P5QkwGfuLGywz+rpGbpTXAF+UOycEWHcuWFEH8lzh8/uSV87T+ncCRQJP2g2nBDDsmvDhI+/kDY22Q0np5Fo+YnL0hU/Fqv9VAhB+rtza5rPqCYTSFn/MgW3TMnAZwGnLMIdsNUQIIOXRtEgKtDwrbbF7AWgPguThNPRrRmmDECy97nVdeNeBt4bn56xCWVhdSUTQNCpWz2SeoKnvcl3IK3FUtlp5mc3PNwpZN98A3ofk8kPZnM8SgO4VaDwPtN8PcfSe4Inv9zYHkH4ZSBvjKiqwZhY6gdxc+wYVy5P0juXg7+IbZsDv56WtpUgCaXLPEoHMHisgHQCSq5kPFxT0VgEF0ApsSyxydMOHbMKM24uWVtLwHIaAH+YBBl0TvnX6I0mhjaJm8pNvIq5px0Ffvxt/RJR+m49c+/SMEhiQAmQLSAV33u5EeHLPkEJBLvq8Zq5ASCP/6pCULXl5+7Pu2+BfOmaZEpHDkd+G5J9Bxw1YQ68Ng464O65aTd+CIN3qMB+QJvTUeAkBwD1r0ChPcp0lj3qwWBbqaDYcyCb6dNUgT9P4jUJn6S0hSLCehzxD6flKJGBC5w+CLF2KnwUXAuhYkGUgK7ysET6PVWB7T8qRMt+kHPj74bgn+KUeBmim5AxgBX9aBZC0dqkpAT8BmiybvZZ8nFZAImUYMFjyEEDIhhtZf88sqVg8IQH8NNY1YeyV9AKM/naeyjvJRFw7+IMfJFnvwzeEap+098GubihwFbCJjOg8B7sCU/YtQD79lJiRkTynlCNDCEN6QgT2HQRLipSfJvf05SDdXo2ExqDn/sz6modjAyfFr59qSNPpTcdQ0LFO8U3AQRpMxxN1hWGABXFGBBKvhtak53vZHAOGrP7Ma7HeoRCTPId7FiSAOtzXIAD2AOiz4G73Xyn0ZrnFuluhdSoPvYoOuwJt"
    base64 .= "gAlASLPXkffFaveppDysDAncHUigSBai6Had2oLBlI3nuQJKnBBDKsMQhAZyextx6vKK5YO975PDDQ/Mx0V//lVYCA15JMtEnsAJv30OZ8cR/LqXXoZAUr8ATo69kYABsBBIBtpUjpSJ19leATimaw3WK8L2GfefQU8eQE5madOU9I3M1VyPm6NGX0afg1NdMsCw+icuczZkYG+0odelZW/Ii+mJAGiG3hKB8QbEuvNsfiKAlC4jDJ1TkI1GeM1t5Lp9G7Wt8ny2vUJUFMdzAOltQEMEW1gC6DgGUmuU4tQlscLyRwN260ZpJ1gCsG6asXTzF62Omx94Y6z2ScojACVFsGQgymJBwCDlowWkVe4EjkQqeC3EYuYWqDyuS/cOCJnY8vloScu6/nDcZ1pYf//rw9P0NZzk+vE2ULsklZSANgj19LTjbt+GocA1ZEVlFyQGaaOQl4DTPauVkY0zYM1Bn/KmYLweAbvxHrK6NOSWPwGfVymEtGWop6Se+rja85q43u6T4j2PLk5DASUCAVATyFbnMI2L12vW15yM9ZpBLPMAxuUXUjDWPK0OMGnklt5MHjL5a535kCRvi7TTeeluGE1DgA5bgeu6xknAjC1dJf4a47RyI+i3UIZnMiUHx9Cy++/eRxfi78rRJJIoIFsbZ2FF2QVsCfT8VmCm/BYQhggU/GkIkUiFgyi+gispOAVWVJ5cxHtaTloCxLDXlLDNoXeEVa+3iQBQjkZmLJ+ShwV/jz6/NG4IOwn3BiDdhB8Q0eUzs0JiZZPIyIJegAxue2qzgD8RSJJVJgcmgWxOQOcVbF6eNBQPyBCBWH4lAO1XQwLq5YFHeF2sdr82bvmvN8UZ815TEvB65g2UGKUsTYfzToHLYODLZB0DGi25nCfLnzYSGU8g8wiUIFI7DJibQ2l5Lhtn20n6w3MA6ZuAhgDSKkDhIW1lVlgexI3KvVfQiRigXLuaYMqDdPB33tQZ9G4/bOH1BGAVyym4"
    base64 .= "gJ/uy5d8mjPWomQCEnsUpRMlFGvUIAE5V7cXrsVDyBVZSADHuNCu3a4NH/vZA+T+m+8poGw6DJE8CYyATVKD4QdJb0xDAZk5F8vpZGS9GSsPlYmQhMqyKW9LLFqGuPoG/JY0sj4Ry68kwJ6RkZuVXSIBWgVSOfe7PO757btiT4u2CLDFbcjtzUImb5/fTSRCSCTAALfbhRXgRAA6UcjDOyEhbqcZQjCwHU58W039HeOkrYzvtBVY/vIfB21WUCoUr3tpmCcHzGvjfB4kgWadEODvyNGPx2pQmgCUI3W+US6Nzyf0CNw04ZQm5ixQ87QJ/L4MqdvsOTCgkdlvKZPSONeV1+2FALBdg68JPxj3hGhukqMHP/ZBWUYwlNrvx/fDizPUZtwjwUulBvQUeChjgJ3kIQC393OCyEhAjrLub/rEf4vQTxLaOYDk+sPR9IUSkXH7bUB5TqEw8Jr4k/H4G5D8018QeFnZ6519q87qbG9egTVkfNQNQjIUMKDPZvbNNeVJXp5MKrKHkMbuBWD79nUKnhRoErBAAPxNQPokmAdmobDOlZeZKEtjr/W8zKpwpAnAGPf+wd2x2u1aVrQcsKQgbmJQgeoUyYA+A36DTMx9AwYlHwGEAUciALGM1u1mLwLOmQBoeMDLYEOuCmdPoZ8rJ7n00snZDkFIR793CH/PzloVN9t/aqz2uIbeonPbpBvA0Xh6TvssFsiN54R7uouwIFORDxJt/u3BJGMiAEsCNH/B5CptkH42H0FpPIcS3fWxGjQpXnzdDPam+MtRCOScPEG+FtDeoJVIoJdhgRm/y/jeTfjJ2N9N1JHHx22wdRt8SN2YN8NUui4ZC3vd2xAA5gAWpElAYjVpTGIkOi8pZgPorgHQuGKarIxmHPwtXvZGfPenb4wV7Hzz431VNqPIqtAG2Aa0aSbaE0BSTFt2AoYBNFxbIlBlZ0to6k1BxvzsxqLS0s9kVXtcHe585OXGDsBGMApbCvA38Zrn"
    base64 .= "6QtC8sajrogI4OmI7bckIM+h5wbg2dwLP78ZRiUSSNc50M28gMabMb8MAfDc9JW2I7U7I1ORo32OPSbFjfeZHP/+7PKcBERuRn5eJxWAzjvw3kIejAvPJJC2B6dVAFmZIBKRPOwFGA85IwFpr50D6KX/KU9uiMW48iRgkwCWL1++RbvdJgLQiScBJC15IPt4wfG13isIUx5KGc12gssjDEbCp3P4+8uTS+iXeFmhEziT5SEFMcAzH8r0QMzyiDJzmqR4ngASAEQJLQFkASyjsbqpDaK4cGTww9h1n+vCxh+7Prw0j76Hb+WLhCtyYfL1X7rJ3oojRyAe9MsHcY0c69zHWkgrC26Pkhg/KxKAAXoGRD6aZ7OuP+bh2X/NJ8Mts0JAhEBDMrL+dJQ+S/2bZGdlqEEmA3VXKMt1t2vj9ofcHRYuXaOrKlY3ve417hXOM+DZeHbXUd8x3o7pdTmPSUjSS30pj2BErXw+PGjiT7AiE+ZZ+wwuMwIwvwsgf/w2IP00WMEKY+H22gmOZikToIW55JgEUyiX4zNFZ5cWruHvkhtnxGroJAPCZFl0v7kojgSxIhaE9p6Ny8AOcWKlbJwoH5+7fQbNetN8RAJ9CjSJyOP/PaeFHb50a1j9RtrRJp0u8kZ3lUMiBL6PP6DBMmeZzZi/Om7x8amx2v0aGhvjcIBJy7bXyEMBrLJJpEey4C3AXmZOjto35qjegpl/obRmNyTGcz22bCP/1A8E/PRRlzS0wntQz4BJ4cCfPoAG0HpWAjSxjEVD5fRU0pLcnf5nYE19x+WqJ2B13VtpxJ1gyNYtcwXY9/aeLStvqzyPG67QTsC67kgA/MtAthGlB6W43sANAgJTlAnTlusFKHVp2TymZWv2w7H/wAlAVBpWWtmLLsopCkNAE5IwSq2KKgA08UbxVblEcTXeBrE6VildEACYPDkZ0I9j4qvAQ68JH//p3fSw/JNr6ioaQnUdmoIjbSGB3940i1ZO9gHv"
    base64 .= "aSq/K5HaTysQ9tm9HAz4BPxGJknmToYGxAp69QRkPkDSidsPv7Fg5whM32SkJW23oLfeAM+tUHyo+l4Vjj4ff3NQ3fqObw2y7hbvsW4qiDneXovFzYGa5gXkU/sZ8LFsArfkJUwxKXDdeI15DN4yrEo6KUfq1/uyFTjtA8heB263cRKQGpiUyoO7U9x/JmQC8AIzbo8wwD4/+hN8BacBMqskOfiaBJAU11tiq2ACfnGLc+XWa82bymgCnZUf8xkF1TyyY++6UA24KvxgzKOEf7dDzcpNLVZBpj7IC0OfOfqhWA24yrXTysDI08ij8VwW7JJPLXySD6YzLr8NYv0xj50LyGQs6U2d3G/NPRl81E1CPBeg4Tp6c3DYlHjVXfNRHl5O6Dn9d+iz95jTRKN6Bbo6QOCVtAJivtY2wFECW328J+VxvMlXJKymt8AeQPmrwLAKMOPNlgF98AoqQcckJnjPoRQiv3EohAB/r67sie/73G2x2otms3Vd3VhzVWAmAlQSC1r+hRsiCgZg5sJbQHBwxJJALeDgwOXoC0jGImWkouCSc0MAg68O502d3iAAlaeRXTbeK8jfzgfA36wFr8V3HwTfGqRNVJYESJ7m+bTtaeddRgZMACJfSwDqMenwqUACcs35bLpEHPKNAke8SqSJqJQAtI0SrxugaIVlr2kBVkYee35ZgwQak329BSdvAaGu2Rv9Tns59E0+IIJG3gzsvnw9p74mMnBxDQKRNiTSYDzJj4MWhwCb1215GUhYqalcyDZckbg79l4jvQ8wNHAkIGWIdUtpSYEffuZVmsTax3zHzwJMzhWYxhKpsholUwAmxcmthgGsliNpDaDtW4gdCKAZkoXqwk06TAJ7Xhtuf3hhRwKQoPJ5E1kjCfBSIfxdddcceIuS5OgsqJAmPQ/L0I6pzXOrPBrgTwSZQGsJgLYDkxeQVg9soHxyTIHamG+kkj5O9Ujf05KqfmRUNkHBMGPIpLjzl26PS5bT"
    base64 .= "58S8zDIAmT7orT9sXrHUeXp0x3VfgOh67p4L+FN5RO6GYMxwENJnP7xjy+tgFKRMHgLc7PGP7wK0a1oF8BMNNBaRRjbH+xo6CargoljrRRaf6qL0KR38/f7m2fTFX1EwA7DsvX9UPgGaKAorsFoco/jme4G6YSYDr7nPIQHHA0lmoFP7il6FfOcOz1lJ95kaNvzo9eH5Oa+lFQBWJpUXy1HkmclSzyXe/E4iWDceRn31lL/pUEAArHJzcrSeTXpOucdytKRqwErxsrZvQZ6/Ip28Agt0B/7GufzISFoqzNLIZiLdAo0fjeFnnharAVfHz/36IZQHfU6MZNd4hVj00wC6ofu2P4wu530jk4B2c4/tMxs64MreR+PcxFM+jGiu2EnZHQkAlgHrdk1fBTYAhEAM4xrnZqU1rRMAhJK1h/w2rRJMlpe2AB814Z+xGiI7AOV9cPwiUD4EyJTYgs5YDLlnZ4/VasssuSlTlJ7zWmUkMjFtUJc5lZvcfdMWfvlHhwC7XxO2P/QmWAHI9wBYBTOyLMlbLAJ9ITdXZpkQXPTqmvjBz90aq91YlgLghuzgmuRkASZ5rFxUDgzuNKaXib0EeEsUKeQ/rSZl2jSZl8F7BogETNv0yMQjbxHibw3C85h9AgOviaf87vmMBGDCOgNnCdBWX20fuDwUZ8frEs8TfJo/xwoZxdwANu4LnhQvZYNMBGDawnrQGALIJOCKFSvMRiDfCPNgTiC+8gZLmjydwF+qB4JMYu1/1J9itdsUVkL+GIT5hp+ALwO9gtq6+qxUouj2fuYBJIsnwG8oL98jAmCwwLmpNycTnsBC95RfdAHw7zMNx/+f/Bn9DiAoIsrQyctaGVWAogwlNL0x+Jv6pwWxGgLLgtBm+w3AnAC03fi81k23QE2Td2z1k0fAZVB5ef40RyBvAPIbi3If63Quv5JAvmRoP89GfSLbiclI0AtRONxKOgLDoGGT4+S756JMUD7mK8CZ3FjOJZA3"
    base64 .= "zr2eCxCzfuDyFAMSaL+A/AagYgHL5bJsHXgv1Q3XYmjz+vJnYXyn3wUwqwDvrN0Pg6SGJjahhuTXEqx1skqcCaR4XlZk+g5+T3z/F26N1YfBbRbLI6+5MgHYsaslAwtGA2g9LwDW59H0YmGM5cwJQILkF4vD5SjIrGvKYcDV4UfjHk/W3ylSgyxdPLqoBa8tpef+YU/g68MfQVdYAWx+bFTbqm1H0kqgFqCJTDJ5eDLhfhFg67iffy8QgMoTs0qsVs5YdokIhCQs+cBRNn4ZErBvQ0q/QPt2nxy3OGBqfGr6SiUBmjcxwLOg0mGqkfGb9AtafDN8tn2R0tGOQXo7kAggexHMlKv5fP+6uqmt6TmsweAhQHMSEN4GrGsaAjQerOCqaBou2DfAps3LeusB/mgHIHQcd7YohrxFp8BnADbAZ4NR3Ay8Jo1VfAxm34EqnLQlbQtOJOBJxNSL93jbr1h/CAOuCGdPfiEpYoFccyXKZZpNnpoxonUPpV/gb8mKnvihL9wWq915WZW+t5eA7WSGwchMVhJIHnaLsJMV5FerLt6Dsf7yvr8hl7wu8ppE1vaerOjYPKlf2Prr14Sug0/H53M88MyDrgl9v3wHGplEvrkMG/1grwukkKXxOPH9yJZfvxtA+wU0DfYhnjsMWXwV6td7Tk/guuEByB/vA0g/DCLM1QHAmdJhen5Ac+6DKKFvGOVvpoe/i6+HbwBezVtN2c02nSyKYxVXvQAzS49gll+y6UAAdrxO+VIaBb8omwBbQZHK0XtMADIEyYcaqIyh2ntqqIZdFW59aIGxRB1kaBSjIW+Xvqi8mIa8gBv+8jLNBcDuQAt0bqNYb5GFBSo9tx0KsEwdENXlx68EcVBrneSZgdi0pUlGMiSxdUDgfRt5f9D4H+cAxANgAqAdkaQ//SeFLxwjvzFgPAGUmZGpyLsAevvbgtoPrk8SQRf6Vb8TmOoopGnU22taE2+98o5zANlHQQsFq9thlNAq"
    base64 .= "onX/i4EFUlJMH2TWFf5+Mv6f9GorKo4oZVKOEpBLQRRYlMcqdBqrWgVPSqnKnpSrAXxtU+ZB2PsmCAGA9d9rSthg/+vDc3OSK6ryKsimY3wJ9AVSxT7gVYHvj/tHgK2y9rlVZvgcVqYeqHC0br+LswQARxyvEwmQF5DuU9li6fN2iAy1f6Fdvi9NH1IbU5uTN5AImOTP+y9wCHZlPO6C9EtMKEtZ0bJAcqBuBJ+2EI/3/H17beIb/VnI1ylQumYdPAS4pUEAPATgz4I3C8QCzHnGaGZFAO8VlgM7Npzj4T6RSvodPPj76FH344SNAlA6Xy2rD1aJjJVhBbJEIJtKrMKlfE1Fy8uyRGRDATCifKLUCH7clhuqPa4N2xx8a1j1unkHgF1QCCW5WVl7RYPrjkRs+hX+lq3qCVsffCt8irwhJ/Gukkxy8sV0hkRzcuRxOr+1aV1/3SGo8QbAeJ7PIzTlmvdLao+VuaQV78boiswByB4MeE7wwoZeHSffm3YK0uagNCdQAqPIvGOaQt9BsP2D/eXG7BJv0/jzUl0SVwI/Di1qJYBbSwQAy4D8RaC8MRLyCpoPUWyYTe+PEvw1K+jK13riB794C70C7AhAO9UuvRmFScBkBZA8Cmy7088ol6TVkCxaUkapwykXBC3TKqik400paX06VEMnhQN+zO8AmHVpH0BpPOmW5CZp5dwvCdoAFd761wWh2u2aWO3tn8ussBgCsPIV0Nm+0WvbByAH2f2HR/uNwDSWF3mpjIWg5ZeBOtUnfWB0o9l2uWbQ6yYsJDok4s33nxYe552C2UYbK2e/a9CN89UIOlmTcZM8hXKlrgZw8/I6/5CpK6dxj9rJBJBeB86GALwTUHcdmcZkLGQnl1zFXknx2jXaCkwfLNt5RQTw6HOvxi54iw1ByTO/2pnE5BaEokQCPjry+JAVg5biWNFQiaxiJ8VJ94kEVPGN0iVQiMucls28AlIaevnHzEyHauDV4XtnPK6W"
    base64 .= "p1Pwchb5yT1VMN/x5trKWMqDv3+f+E9aFeDnyECYPWczSDzJ3rwpaNOIDHE+wHgD2l+Sx8pMypb62Y03JGPPtR+LBGDj0hJhthID10MmhZ3MTkGUl+yvYPBlQDbBy17mBZqz/nKd95OUawmgNFTQcm39/rpRR7rPQ/y7GwSwZMkSeBuQXgbiCcB8kwEc88ZZxrPKKOD3jVfS4PteaDbA3x9umRGrIVfqr8Y02Z2Bn50LuHMlEIJQpWBwJ0DzPXmTTEnHuKyOWJRUXD3WEtEwQ9onljPtBagGXRnOnPRi7wTAcs7ll1sVJQHpExmWOZIVBZOy4G/1mnbc5Wu3x2oIkYAFcAZCmdTUHZRJJklGdmMRl6MW3nhTHsBcj5el3Y3o26N5mNCpDuqbrCypi9pnCEAmY4UErgvVwCvjp0s7BeUnyM1kX4MMJL4018Xy1nhZmjVpMjzg0YYC8TiMKfbs0aVHD6Cuyz8Oqp8Ewwym4EJhjTh+eDlvNNamK+UxQdarfz7xCXqVVbeVGmXKQGUVx4zzUYF4zGfBr1YpWY+kVLYMY7FEkW1+r4im3Py+kEVS9rQL8Opw818W4KSHfX4vk4bssuumDG1a6atSuSLrB/+5JHTvOSVUe/POORPw2m5qMhOdSZ4ymef2Ahigi0wzAmjI1MhNVyNSvbafdYhggJ/knkghr0v2BwDoAfxTUEfovQzWlUGT4rEXyG8MFPpB5CtyteB1+q1YaozRJU2hbJvf1IF57fDc3NMybRscQcBKQ0cCWLRoEbwNmH0UtOSCwLUwYNZYqdwfrZfgQ6kM3gAEfx/96X00AShv8WEHM6Nj5yYlRMXIZuCtkiZltEqpymnAmlk/pzx20qpZjynPAF3KpPZaV3dqrPa+Nm7w0Wnhudn6OwAqF9/xuaxyJbMWwitZJyKWuQE5Qv3HXvR0qAZOAbI1wxgDSl1Ka25ySnJzZCxykefPXH8ryyQrqovrkXo1jsq3BsDXmYLtZyFy"
    base64 .= "2YUpE4LueaBdsEw4eFK89NY5TRIokKgGlrliRGTN3oN339OGOhdnga4ByszT+pD1tdaTpZfXgYs7AfuEOky3+wBSxQUQNx4mKVzOcM0G2/vpXBgSwR+WrVobt/z8TfgKcBov8nheFEc6NwNkOicgGkU0yqZA5XI0nSUGVogM1OYeWZyk5AoUn88rJE5qwUc7J8UdvnRTfH0N/A5AkE9FN+TVSZZkdTrf9yEnbqPI9NZlWNPTDgO/dS/83h4t2QmxQkDAJGCm9xyMHH1avZ/S2X6jtOaDpWa7rr6nIeVpuTL3k5cr9xuGQMlb0vGeAPNSFnoANh/owh6TY5/9r4t/f245koA3hA25c0D9fwt90TGYPspIQMqTFaLMOOTgl+FgqWyeBEwvA2VDgLZ8EYgSF7f7egbUhjXH9EIaRaH4YYJ5QFDGx19cHnDNGHcAJkAlNmdFEoWyCtZQvA4WgoGvim7KRMURBTH1pHyWKIwSNoAv7bKAYUUefGX85M/uwecFwSa55jIuEbDIOrmY+f1GsErTVE78aCa04+Gnl4b19rqWXr0GTwCBKVaSLaUFpJMtPqfG5+DUNAp+TxapLD0qWA3ANY3IGO7JuJ5ly5OZlqw1reZp1ovhI9fRb0fsNjVs88U7w/xFryMJdJKp1+uGfEtxJmiflMqzafw55knxmYdg5xhMuTwEKC4Dwj6A9D0ALZBBX2iUKqUol/3qLx+94nr3CNJBI+Wh4B4o4qR754dq9+v457r5l18Y/NmknCiZdLQBXtapfvwowG6QC8epYuQeRqrLhpRW7qe6xLoVFG7AlfEHo//OXqb7YGWH4OUnVp3cxibz+/QYGi4qkg98Qh/dr//4w7P0A6w4FGACwE+KwXjZyMWTQeaip52QVkbylqHmMf2B5Qo5iIzwRR75fLrrQ/s5towAUn8TcUs/pHK9LpAnIvf5+wH4Y63XhgN+8ufQ5h2UVo5e1la+JbykuHT0WGjk6WAAMF7PIV8O"
    base64 .= "fJvXls8eQHMnIBBACIF3AjYVpgRoteqFh7AWCgHuPQcXPAEce/GLoRoCX3PhcZpa/nxG3p5TZ9qOtsBNnd7lN4gw6HPLnfJbZbF1egLIz1P5svRHE03TQtd+8FzX4ThzwjX0WqqVBcgAZZYxOstfZO3lnnW2G56ZvpL+ywiAPQ6WfQRl3+sH98MvDLkJM+4LK7vMOzAegicHK6MG8PnbiLhPQuSYyz7rAzymLb5MvPrST95fcrR9k8COwRMLEsD14IEyCUwOPz3rSRqbwnjefLGa5NeUqZW/GjjTP5TW4czhq9THKZ3g0ZbTaZ4gXbMH0HwXIPtpMBwCmMo6NAKDsSZ4tK49x8O1KqG7l5+DYIkADvrVQ/AdN/7hTGB3+rhEIgDu+IwAjNI0LL4orw1pUjErT8b2zhvIFckeTVALafJhHC014e6/fa8lsOw1Nd7xCH0FKMmCjsm6JBlauTetAsvQjU1L+fTcX0N63oPx2POvxg0/fFWo9phM7caPbDC5FgGfrrMXb/T5fX+Q7MhNT1/wIcLM09NKjkwIyngd2mTrBdkiwRqS4g+uZi8dmfuG+NN8DuVDAsDVJybAgVeFi2+YgbKhbwfkMvY630nmvcX5vuqULrtv82Z9KbpAy/mCU57jKxOAbgXmwnAfQKGyvKJCA+2SRykfE4Uviz5fFeKanjr0/crNpHz73xyqj9xELpls2MDOYcAVLX9Ssi7wIJAMZA/4FDq3lsy6iDppKPesO5/y2Gt1/SEOlV+Awh8F4Ukz3QG4z7Wx2uPKuPknp8YFS9cwAfBn0J0MtWM94FluDSLAjk9xunPMHzFIGaIsnIeXBodf+lSsdrmM5Y6vX9NzwHAAnoHBJ8/aIAORj4nXZdmsj8wnvJycSfZUFvYZ1mfG+tgWGJ4AsdKSHqWR30OUwD+XLitJWfnpnO6Jd0H5umBOYK9poc/HbnSvDyfQlsBbDFb+pk8yEsE+MOcuP3lzcM3g9nWU4qguWQZM"
    base64 .= "7wLI37Jly4wHAInffHxSBLc/l2v+8QJqfJ6WiIbi8KeuW3Xod/itodpjWuja/2b6pVuyQNCJ3ClAAtBZdvxvWVzcvHRUBWQlBCVB15MVkJSQNoTQOFCsEr1OmojDuJDZ2NEpE94H5SSwYB37Xk/19/t9PPBnd5FFkQ0nqAhJGToqlZMvpMssQS9pS/f8ZC/0O1m5EPf/yQOxGgxDFvmxUVi+dAQgRMfyEPmSfIxc8J4BtSEJImCWN/VzKgtlR+Rt+xB2idJ7FfxaNbRpH4gDkicCSEOLnPRtH9KRwS59r9uEWS/g+QdeE7/2Hw9Tj4m8/RyLk7feg6M9t31l8tiykASkjzoZW5Mvv28mCFO8EMCNHv/kAXT4dWD7EHLuJ/z8w2QPYhthBCFKa1mM9wCEH5z5ZKh2nZpe2NAtnLxjS4YGsiLASpQ6OFlz6fDcQpmXQd5K4PGlVeykwEmJs/pVgUlxdSwN7+HvcU287/FFak2yDjQysjK18s/uuTgANJKCKwOvO5SblWm8gGfnrIp9PnojbpNFK8s/LlKUhQ1WDprGBInL0sEQyvRzJjt7zj8CikHAnyYqUzrwCmSXn69LVnMS0TeCTixi34dql0vjvt+7gwjAbBEu9UGna9snmQH1+fAoodN9pxOF/jb14UQvTwJ2IAAeAngl89e+Mq+4RcUrNLAhJBYoyHfRsp7w8Z/9OVRDrgzVwMthi2aoBl2FW2erwVdRGHR1gKU0DIOuiNUgOMo5B71/eYobiGmpLChXwqArAqWTYOrENK4MLAeOJh7y4bUcbV2XxWrgpfHdB14XL719HisSfwLMy7wg54ZXUJAtllWSsT+XehrxQOb5z7Ld9OcFccuDpkL74QdM6QOt8I2GwVexbK9kefAzY4BnvSzJEmVl7ts+0gBlgbxZ5piey7FhkAS4D3K9IlQDbN/YfFdw30GZXi9AfyRIvVI354G8A64IVb9LQ5+9L4/X39/htwXcph4rV+wz8/Nd"
    base64 .= "KU8JA9QHpBN07XUjM6il4HYdGv0SD+Amj3/5HoASgAdxo5IO8b6xpTSleLszTdak4e+uv70czrnmuTDuymfD2CufieM4jL3i2QDhzKueixDGXfEshrFXPhvHXP4MhrF8DUcbh2mvfJbKvALiKGDZeMT7GuCe5Oe8mgfr4HLh/ujLnsYw5vKn49grnsZ6xl7xTBhzxTMB8l55+6w4bzGtK8N7+en5HTD52ntP3tNqhE7xhZCRibE0/g1C+Ht56RvxsltnxvGTno9nXfN8PPPq51gOz8YxHEROKEuUDciA5En30vWZV0F4Lo67SvKz3LEcI3+RM8pf8nM/kfwD1pn1t9T9NKQJ466EgLoCR2oPhTDuquc4/jk8R91C/Xqa6sTynw4XTnvRfLMhDdky2bn3MzRNof8aODH9QN4F3W+kK+HSx1m90TR4XzyAjgQw184BNBpXsDi2ElupVdTk6qeyGq4PptWGYoiRlI/HBeST/o/7+x9dXqc/aXtWnyXZhmWwcirIWa+5j3Ige5mS/BukXlCu1H/5sEyGA/8X/zXk/5/80/wKcNl95+ZPVI6uDwQ78qIQyt5hxfdHx+DTFSYRKV7ONT3/MEir+VnwJfhJsOYPg7ypJ+AVU+Kcy5MBXtL7fI50SiShZTbymjRyzj+MQflSvJSRyoL4HIQNYWJI7jGuBds94nYWXY/8sU5oB8tD626UTc9k5Y0K49NkhEFgTUpZ7qtOiiXxvo/ttTwrnbt2qNdmntXez4it3AZfHgTfXqvc6R7/xp+pw3suGjo8v+brRMD8PP65NR+mKei+j/OhZEhL9bhy7NAOzvH5fX7pU80D15pGfhkoeQD5J8FkI5BUyjP0rlBphG8wpPOdp/ckv7+vYx33AHgkBReBaX1ZmoLgTEh5CnE+r03D9ZLw8jajkto4ZPb8vk3fOSTL0LyXAt4vPCvJqwNRmjy+fPEIsvJtfn+t8UZGNo3di86Go6gfqgOSxvaz9LUtx9Tj"
    base64 .= "yCXF+76xafK6s/yFPEIEHpz+OTqGwjPDNQSPnVJeOUccmfwkm0IeF3y/allJrkIAzXcB8ItAOgfQLLwY3kqj3kIaDK7Di2TBcc17rERG4HLPd0iKt9aL61e3rql0qRyjrAactgytJ2N6lx+fsdlZkk+upd5MjlYhjPvX6VmzfFJuB6tHCpPS5fnhWOgTDpnsCqEEQrFkIjuRp5ej1ovpnDGAfuP4rPzsmpeaOV0CmOy/aE7SKaCkftcHJXnbbwH4/rR5rZyzOgtxWoYMHwr4KMaZc24TEUCnbwK2222aAyg0hK7NzyRJwQU3X/JiY42w5Z5VQFU2l0863LajIdAOnZDl4bLsBx18+lJcJ2Wl8yYjdyzbB/cMXs4Ssng77Okkjw7laFppP6fLAGTOO7UH88AQJrP2/DuRhTzSz5KvlMbXnc65PnedPScfhUBg/4TVIcnf0A8tW+Rghjesq54IpBzU22KZJt4/J7dZy5d2+3Sl9pb6w+Kp030rI0PaEM+rAM13AewHQXKWT+clUEjBxTgTbxXCdmKxTNO5jXu9hDx9oT4+l7Y12mjzc3yjs03a0nPjPYx3FtbVJXEemCl/ufxGe3wan7dUr+0PLwPJ7/pQZEP1N/PpPVOmBY60RcotPVtWDqZv3nvTYNuVtT/FKSGZdmKaghxSuYVzk6bYL3zfg1rJwMXLteqD5C8QTIME7HObdFl8aSuw/R5AXdf4PQAdArBbRiTQudMg3nsCncBbKsMqmi0jS8cPWsrfW56O11ZAHNdgYCm3A3n5Mor5C+m0XJvGH/kc6zZ5MlC5tkteOS+lKwVLZvY5rZdm5Z7JwpbdeA7zibIOwZMfPR/Uy/Msvs/ds/SmD3rfth3LaPZVJmdOr/LjeAJgs0whhFIZPnhZpjI6PKOVqWmXyqVwX/uyUYb+OGgHAmi3Z8gqAH2ZRArNG9xbh0oDGo0rdEYx+Pv22pxnbGjZ0wvYtAE71Oa3HezqtSDyz9Eo+y0E"
    base64 .= "q2w2WFkKEG3ajvWX4uTax5XSuZC1z9XTUFi+bjxTIx0dS/qSgaXQL9lzIxGl55XVl4Y+WdkVZOXbK8OAPM5cF8qwZeXPleQkbRdy8/VmZXqZufuqp0Y/svySjs/t/aTbWqbsA2j+NFjjm4Bq/ZsVWyGjIEqVukZ2SmOF2ElQXlkgnR+nafACKllEKcOlt/WXlDNTOHteCm9234deLGUn2fk6rLI08r9JW7I+NjLS/IU8tkxIY+XpZSt1dMpfvO4l2H78zwwV6JkcybIuaZs7yKv0TKUgbbOk1nx2Kqu3OlVHs3wFkuulTWmiGY5tWQVIHwSRP78KkN4ExIxNJfCdW7IU7r6PeyvB5uvUAQ1gFsqxQQXrhc7nVujCvPa613oMcRZDlq9Zd6ncBoDNdabIJr9vZ0ORbOiFfKSs4v3C2FTbVngOKcvm1/byeUZEpTSNZ8nry/rKl2OOXpd0ctO33dXtg63PlinnWVv9tQ8OQypb6YM3aYvkkbJSuek+rQJ0JgD8cdCSAHoNJVayittLGWXFcg9bao+Lh3QqGD56YVuB2vKyvCYdWIaszNJzcHyubIU0Pp92ZIdyTYC2vJXOt+ltf8A5vt3XSV6czpfjA+bp1GdettIHb6FcCFJmqWzfTqynUK6kK9b5pvKT+Hx1SuuBo8tbaqu2z4VSnJbh22Rdf+ynZh3Z0cf7cxN4FaD5OnC2FVjHW6kRUoBVRjx3FVjF8kroG4OehY9DQac8kk/PSw/mBeIFUcrDoVg/Hptpi8F1FhxtmxveE7eH3M6sXfAz0VnZpBx5fRCX+qD8XEUr6H+mupdQSqdlunvSZuof2g1Yyp+VkfVlWTdsXOm+r+PN0qscze5QmzbNd9k8eb9hnT6N6HyjPkpndaLRrkJZEmzaVEa+S1Lq1L0Htn2FdDCXwkOA8rsAIQT6KGg2bmgKO2Mt86ANRTd5VIC9xGXjejdT2xCeU0r8pl4voMU1bD9v0Fsdvq2l4IVt6u/0"
    base64 .= "XFRHs2z4Hh+/spmV39sseieF9PeESEryb8i1kEYVXEgZ9lS48jLZwiSdbJO2QyJuU0m5KY0pzy+j9hJ0E488LxMs7d3Pt2Dn+fhZsntledogsi3qe6ejD1YWXj+yPKkfGyD3wd7rkAbwHUsbgfyvA3cqwApZ4lInFpTVN9gKrvBgnTs+32suZYgytdtt+Hll+LBlls9fY5xM+uiRCUI3hTTziFeSXWsdLi2CTp5R0ls58MdRnIzl45x8nvLZDVhYjm+b63gnG83n2yjgNB4XKZzcM2XZDUB5mwloBYCl4O75fjf3nBfU8UOp2nfGKvr2JeDDZ+bs+0DN97NAB7yMMoIrtAGDk7t/Jp2dFyL2+XycfxZPND6/yZOVac7tEKLjMmD2VWAsIGXKlM5UCPH4YK6Bcu2BrtcdPnfky8H7CgSJK7M5ftWWtLHXN7+wzfzxS/Nn8/FbX15pU3so2HMhD7GQ+Jl//dKvfjzCWJt0zrsU8Vt8/Bo054sQB1Esp4a1YvB2VE4Ocj97JidrSCOKYvsh718hIYrr8JfJ0pbnwWGJwc5WW1n4fsEKbLuNdS/pD9VLXVoMSWfIW5CXjKzucbsJB2nJDcu2Q1XBhuiKaYOQbdZ2TV8GcXEuQ58p1SllCh59WukvOGd8F3cCbt5ut5UAGh83MGM9LNgIA5XHNEwb4x+A41TA2XiMmJw63/9R30OHWCXFDkpEhQTwxtpWmLdwVZi3cGWY98rKMPeVlWHOyyvC7PnLw6KlqzENeAtPvbQkPPLkK+GxZxZhgPOH/7EAw+PPLoo9PVR+Ard0oOphb39NRev859O9lTyqKCQD6Zv0TcFMeTtcI8bw+ZJC4fPydwrS88t5LvtXlqyOt94/K15/9/Nx6p3PhWl3vRimYHgpTLrt+XDbAzMD9JfkQ/kZEPg5D/PI4Y01rfDcjKXhgcfmh7sfnhvue2ReeOLZRWHRq69nMrL57bPZAH+nXPC3sNuXJ4W9v3Nd2Otb"
    base64 .= "U8Je34QwNez+tavCkM/9LvzxumdIroXyMv23npnX70JQoNo8BdC74azm1bK0j1M/WXLO6slC3k7Gd3ESMP9x0AajvvnD2gezCueJQK8RvGwtCVkaVr7WE15Z8np4ZfHq2LPWWJtOv9WGBcXw13++HN6x/2/DFvtfGN75sd+Fd37ij2GLj1wYNh84PHz+h1djGtDBwV+5MlT9xoT19zw/rL/XhWG9Pc4L3UMnhKr/6LDlRy8ERaPqWIlAWVmZwuW3vBhOOOdv4biz/xyPnfhgPOHsP8cTzvlLPP6cv4Tjzobw5wDnx5/7l3D8OQ+FY8/+SzjhvL+Gky98BI/HTvxzPGbiX8IxE/8cjoYwIYXfQDjrz+E3E/8Sjp74Fzz+evwD8VcYHoy/HHVPfPSphdgwIT2aP4BfF2oQiITe/t5KGv1DL4RJ8OrbX4zVDqNjtcuoUO18Rqh2PTNUu44LVd/xodpuTNjx078Na7HvHPmYQAaB5Arh1gdnh2+ddFfY9YuXhT57nR0q6JMh54Rq8ISwwbAzw5afvCT8609vDGdd9kSY+/IqbTeWXdAN+TvklzeFaptRoRp0fqgGnReqgWeHauA5oeo/IVRbnhhOOedBfj7XVhkKNfUtD5xGvLWsDEPSxWCIoFM68T58PksA/l6Wl89pGdDMAcgfDwH4gyDNBihrezD7in0oNtymoc+AQ3h6+qvhxHP/Gvb79rVh289eGd590KTwnk9NDv0PvSYcfswt4bq74Bv61Oc6Xk8WGsu492+zSQkHTgzV0PNDNezCUA06O1RbnxL2P+KPmAZw0//LV4eq71mhGnpuqIadF6rdLwjVbheGasCE8J79LwBvISkWB6477PedaaH64LhQ7Tiewk5nhWrHM0O1E5/DEa4x7qxQ7TIxVLucHaqdJ4RqZ74vAa85wLlc23i9NzFU7zstXDjpCX4OemakgboOf3vqlXDBVf8Iv532bPjtdc+Gi6c+TWHaM+Giqc/Ei6Y8"
    base64 .= "reFCPD4FIVzEaSAtXk95OsB9Ck/FCyY/Gc+b9Hi8cPI/49LlbyhdXH3rsxGBP3RiqHY7l2S4+/kUBk4Mgw+7MrR6iLwbepHLNN77tznhI9+Gn0u/kGQF4BwGfXI+lT0UyODsUA0+N1T9zg7VTmeGd+13fjj9gr+FtT3EIL5s0Q+o5KtH3xSqXceHrr0uDl17Xhi69jgvdO1+Tqj2OC9UO40JIy76G+mVDNGMfjbKLFwn4sgJpLdQtPAFEvNpGniSOBuv5ZnnSe8CdNwHkH4XgAsixjeNLVVeivfXJnCjVIHhK8C/nvBQ2Gj380K1PViQiaEadE6ohl4UqmG/DdXAc0O14xmh2ml0+PiRN4bp84j5kYzSuBjLuu+R2aEacBaCumv380PXbueFrmHnhGqXseGT35uEndxq1WHgYZNCNeAcvn9u6Nrt/NC1xwWhGnJu2PITl4TFr65WpUI3Vh2UGD71o6mh6jsBFb4Lw/lZQIXd7Rw8SrkYD8+3O7cLjlA3XlMcACcrx6WvdgNlHRn+MO0f2Bj5k2f/1Zn3heo9J4eqL1i280iOu57FYUKodpEApARhvDk3AcgGjpC/79l0vv3wWPUdF59+aRmhP8Z4+Q3/jNWOw0MF8sM2mucccFYY/KXLgnhvChCj4PI38pKHQ7XrmFDtPD5Ue1wUqj0upuPuF4Zq2Pmha9jZoXvY2aEL5UqkgPIYNDFU248N+3xtSpj98mtKirmukWwOP/Y27LOuPc6vu3Y7t+4adnbdtds5RAI7jw0jf/sItkXzKZB567F6AgKoTkAvxQea6RdMdPiQTCeAN+YCOgyvBeRZvAaK50nAIgGk3wXgQuzYxwZfuWdEDL4hvLvQuFjYMavfaIV/PepGsm7DADwEyO7dzgvdCCYGy+5gYc4L1a4Twwc/8bvwj+eXYH6a/U9k8sBjc0M1mCwSdG7XbhMxVP3GhwN/OAU7uQd+BPMw+OjjRFAIBiOkB0tzTtjyoN+HJUQA"
    base64 .= "mTLRvFQMB/1waqj6gTKBwlPb9AhKNQzqJIVFAkDwUvkJ8BzQEgnQmRQA6EIOShIgi3NCtePp4Y/X46/UqMKDDOD8+PP+HKqdzwwVPNMe59ORyq0x7HZe3TXsHAgEJrwPJAnW9mwsX9olJNa1x7mha0/ql/X3vCA8M32pAvfyG58K1c6jKR0+KxyhjLND1X9sGHToHwLIGoXmXWsem59w3oOh2n4kghmADoGID9pFbesaOgFlSl4G6MfZ2F7sL7DgO44OO3360jBvIfUZlo1zp6ibGHfEiXeGqt9ZddduE+uuYRMB/EgCFZS70xlh5G//Ru30XyTCea40d5HpuhvmNrzhzJDqXEuvy9UpL1h0s+TOq0bqiUu8z9PxmkiDCeAOj/98JyAmzoHuQd+pMp07MBN+dD9/QOqlGA77zS2h2mFMqPa6MHTteQFY67pr6MS6a+jZ2EHdQybW3XANSgGAAyu946iw46fOD0uXva6TejJr/MBjc0I1GFx7UBoIZ4Wu3SaEqt+4cOAPJqPSgQcw6DD4kuwEUCJShqET6+5hE+tqyISw5Sd/G5a8qhaFlVcnKMNBP5yC41xUemjnkLNYqXjMCoE9ADyCB8IAq0BpMZ5AjwHPJV4C5JcyTNxOZ4Q/3kAE0K7bMMmmBHDSRY8gQRIRAQGBlYPnA4tHCt81dAIFuIekcC7Le3zdNVSe45y6G/MCWCbUaCV3vyCs/+GLw1MvIvHi35W3PEdjaEgLZYIchp5Vdw89q676ja4HfelSJYBMV/jLz1fd9hz2JfQX1jtEyphYV9BedP0nhGrQeHL/kRDPJkKAAOfwrHucG6odxoaPfv/60G4j1MhCk04SAZxwe6h2GQfP1+4edna7G/ocSWBCXe04Moz87cPNdjL4MyPo9T7zjiWOLD4UKIMcDTRaK05eQsgmRoUAOgTrldtJeOsJJMIiTCIB1HWRANIcAFeeGpUqkmslBAG7vc9x2BVuAkQsAcji3KseD9W2"
    base64 .= "o9jaAdufW1fDzqurYefW1RBQCA5Dz8F4TAPuJow5P3hq+OXY+0SmIt94/6MwBBhLSkWKAp0eqr6jYQhAwGnXYdCXrwxVf1A8BgcAeeiEuho4vn7fxy8Mi5YmApDAHkA86IfX4oSXAmoIKD2AamKoBoArO5rmF2AuYudRodqJJ8l2GR2qXSGMDVXfsXSEsMsYvjeGg5ybOCgH0mw1PPxu6j/5OYAAyAOC61MufhTnGwAY3QAOaB8+H1t+JVZQfIqvhp5bV0hi8BxMDny/G8kBnhEAeW5Yf+/fhqenL1UCmHTbC6HqjwSXwMuh6jumQQAITNaJV5asDu/92G9DNYDbiXIUEphQV1AnyHDghLDJPhfR/MxO0K/jyRsQ3SCiqMGbqXY4M5x/DZGjeEYiG5wD2HkM6FK7axiEc+GIRFjtMLIWAshce9ZjqwMp3g8DCPDmT3UztFqA+Dye5m4anhHKCXGSY65j8G3smB7x2PxlILMPYNO6rmcmAigXKkAXkHdqQEYQkpfPQQCLlr4e3vuRC9A11zEZumTn1TjxMxAm0kaEauCZAHxyX8FKDz6z7hp0Zl31Hx/e/pHfhgWL1VVH+f/p77NwJh8VZSiSAAF7l1HhE9/jVQAkAPjW+5kI3G6wcsPYAxh4JhEAzwGQ60aMLl8pPtASwJAJVAZYvV3HhI9+/5pw7V0vhKtufz5ceeuz4cpbnubwTLjyVgjPhqtuezZcdTuE5+g8hQjh6tufDRAmQbjjOQwU90y46tZnwsz5y9XzEQWHcPx5fwnVB04JVd8zQzUY3HcgTAY+gArAhTI+F+XHBFODawxx6GkNmdgGkHSD94Xew3k1ECXO9A84MzxJHgCGa25/nupC8I6vu6Bv4Aiy6DumHnLYpaGnhd5ZpoyQ99TzHwzVdqPAqtfdw86pu5mAqa0w53B6+PRR14f7Hl0Qps9fFR55ZnE4atRdodp1RKgGgYcHpAN5JEAfj663+9eLwqrXehBZ4v5D"
    base64 .= "+MqvbwDvCZ6p3Q0EMBQ8gXPa4OVUO4xIBGAA2WlMTVZW9EJwHWP92mtxzYMPhhVnnhUWfvsHYcFBnwnzh+0d5g3YI8wfvE+Yf+BnwuIjfxJe+90fQmvWTGmbI4Hydt8MVwW8FXHor3v7aTD+IAh9D8A9cKMBfO0b54Xlhw3SeHjmsZc+GqptRgQYgyXLA27puWgV3vGR88IB374svH1/mMWnsWz34LPqrkHj212DJ0AH1jCLPuEqsoZCAPc/CgRwRqgGsTKKRdp5VP3JI9kDqAMRQN9xZL2HYHloGaqBZ7XJA6BVAOkcGBKJB3DgDyaDOxnAAnWDRRkKSgWKdEb48RnklfwnQ6c/n04DmA8gAOP9hIlXPhp2/PjEMOyrl4dtP3dF6NoNh1SBZMAWfsjEeqO9LwgDv3RpGPTFi8LgQy4J/Q+5rH7bnr8lr2DIOe1qCAIE+gPnUXb54mVh0KG/D4MPvjg8PxM9AAxIADuNBLKtsU8Gn4V90w3y3nV0PeRLfwgw3IIHIf2gXVyrX+8JO3z6t4b8cV5CSaDa/rRw2C+mNZ4ZwoQrHsXZfPBcoK1o0YdMbEN/V4PG1tV2p9TX3/0iyQhlQ/L5KhDAjqPr7t3Oa3dDfw09G0PXsLPb1fbD65EXF4YATo9FF8jyY3L863n22bjsN0eHBTv2DbOrDcKMqgovVlV4CUN3eKlaL7yIoQvvza6qMHezd4UlX/t6aD3zHBaEjTR1UIB6E4aKc20uSBp/5PPOrwPzPgB+F6Dz2KNBAAbkUBkOD+R+YbIDOgSUYvCXL0cXGdx5sOrdQ84ky9H/zLDNp3+PS4KQGI5bHfR7dJm7B41vdyP4wYU7u4Zx+H7fvTZTkAcenROq/mPqatD4GhQRPYbBZ9bVTiPqAw0BDDzsciiTLN6Qs9pdQybg2BAJ4GMXhEVLXiMEWgLgv4OQAMZA29GlRGWCseROY8O3T7mT+rJNE5Oyy488CZIRW6dsc5V4Gnou6Xn+"
    base64 .= "gdLJmr/2A9dBKwFvrOkJq9+g+YDLbnomVLucEdDq47j6bJQbWObtP3txWPHaWuwHkMWcBSvCO/a/qK4GQToAFIBjYk1r8OPCX59cgM1Zu7YdWmDRydsNk259NlQ7nFZXg8e3u1GOExCMCMhdz6iHfOn3PARQpcZ8f3liHg3TgJzQ/WdXftg5dTVgbP3OD4/BzVyECcgjwKP8Bxx5Xah2HgceDdUHOjFofLuCft729Ppno++hfuY+gPOv/uZGWEWqu4cBWZ/bBnl0DwVdmsAE8FcCYsElV/2We6wH7dlz4pIjfxRnbvz2ML2qwqyqO8ypNg6zujYNM6rNwvRqs/AShxldm4ZZVR8Ms7v6hJnVhkgQMzd7Z1j12z8oCfg6MRjMeRIQnWrkKQQwGB1XAfy7AN56F0MHy68VFtgTnvPvT78cugaB6ziRCWBc3T1oTN01aExd7XR6mHTn8xmoL5j8eKi2ORnyUIejkk6oYea4z97nhdkLlmva+5EAxoJSkuIjAYytqx2H1wcdKUOAEAYecim4v6gAngDe/9Hza7sMKCF5ANfCsmIN6VGRADBg9XY4I3zjhFtIcUn59PcRHBMb2Vl5GTlyPOT1fQHXTVeQyFXkcMWN/wRwwgQaDpkQnEgAY+sdPvvbsGZtS9POe2VFePveNP+BAAGygOeBibdhE8Pfnn5F0pJZZVBdffMzodqeCQA8KBOqXUe3hxz6Ox4CAOkmMJ5/9WOh2u60UKFnwv0kQ7Udz6gP+dX1mE63UuOEHj03xE+86olQbTsyeYMQhkzENlQ7n1kf+GPKD5ujsjkA8ACQrIG0YQhwliEA8QCUbJtLejyxB38rf/+HOPs9W0YC/oZhdtemGOYA0Lv6hOnVpgr+6VWfMLOrD8YDAcys+oQZlZDE+kgeqyaeT/X3Mi9QxJnXAxvvzo0H0Px5cPYA3O8CsMKZgrwydqqMgvMCeBZ9/GWPBgALWCe10oPG1dWuw8MHPnFOWLW6h5SN"
    base64 .= "xT3n5eVhsz3Gwtgexn3M+uPRylc7nhJuvBfdKAy4D6DvaLRm3YMngJLUmHankckDAAL44u/rapcxbLEYxACQ/uPbW3YgANmmfOCR16IF6gYXFNtzNrVn+5HhmyfeynXkxGdDJhMLdLfkmo0F3ZJSp7JBfaD+y64HAhgO42WWAQ51ahj27PC5S9ANF5nBNunN9z4nVANhMhOe6RwiNBiLDzsnPPwUEoAop4LqKiCAHUai+4/AQjlOhLztapfR7cGH/K5WAoD5ChgCxBh+PfaeUG19OhETDOtwCMGe2vYj6uG/QzAi1+AzMviFAG59cCYMPbD/KT8QAPVDteuZ7T0Ov1w8B23r146B1aZR1Fb1VihUO4xql1YBvGXFyls9ccn3foDAn151I5gB+LOqzcLMrs3CzAqIAAC/KZIAgX+TMLtrEwY/AF8IYFO8nlltEGZ2bRDWPPBnbIP1AP0yfGPY3em8gFMojz2AJgHwJKAOAUS5RAml4t4JIK9cJkr0nXEmgMOOvjVUOwCYwU0H9x8njgJsKvnsUZOp81kQcrbPN66E2XUkDFQWGO8NHFtX25wSxv4B3TcM9z0yK1S7jqphTNg9eDyQAHXyTiPrg5gAWu06DDz49zCxhZaRFIItSP9x7fcdcG7NqwC5AJkADjpyMs4ow9xB9+CzOIDyjgzfPeV2rENkqB1qykjlQUenIQDuyzfXml+uTZlYhttQIrPSkOUKGALA6gMAH+TA1hZc8+0+fWF4zRDA3JdXhC1gQnYQWGFyjbuHjq/RpR48Pjz0z5cxnXoeDKorb3oqVDuORFccZYGAgnmAM9vVziPbg754cb2WhgDZhOVRI+8L1fZjyPoDCQwaW3cPGktGYPvT6/MmPUptI7Jhbwc8MGrvg4/NC1X/kaEaOI4J4CwcAnQNHt+udh7R3vUz54bX3yAPRzYCHXH8bUhW3YPBixzP4Swiq+1HtEdd0iQArDttAY/hjTfiK5/9Irnu1UYIfgjg"
    base64 .= "8iMBcEA3v1ovzEKSgNAVZlUbs+Un8ANBYADCQDKowoL9PhkAO9zwRltUFoX4txp6nQQMHSYBlQQ6VG73DPh5AVrLpGtQcNj1B8tD1S5nMAEwCQAB7DAG989jR7CyMevHI0f+CdZ61VvoGjim7hoMCjMq/HTMn1SZ//bk/FD1G1tXkAYDKwbMAXyfhgBEAH9gAqDxMbm9E9pV/7Ht9x9wriwDYrupMxSQAecAdh5NlgvKxzrG1bDd+Ien3aZtMcH+leL8n71fLEfaJcRCL92kNl4J1hmWDgefhXMs0D4YalW7jKy3/tQFYZUhAHhp6h37X0TewpAJ7fUAGEMB/GfW1cBx4c9PzMd0OOdA8xl4fQUQwA4j6kpJkCYBcTy+08j24IMvrnkOIJuw/MXYB0O1A4B3fN0FIB4I4BcCGFmfdQURAPxB/7daLR7iCMnPppUe9CDIw+uG4eHAse1qh/+o+39uIs5XUBlMAMeB0SEC6MY5CwA/kVa13XAlAOnr1O/gVYHStOLLnzskwuTeTARzsugQkAS6NgsvVOshQby89Y7h1X/9dFj8hUPD7P7DMH56tSHOBSTLT8OFWXCEMrs2Dmsee9y0w+AMSbC52ch7KZLWe5MS2AMo/jSYWQWAzGV3P4+jdPm1TUNHY5ni/EWvhXfud16AjSJgyVE5h8Da7gTc6nvJtKdRAO12K7ZbLSgL5T/60sdCteMYmAcgYA+GWXjYynpGOOBbV4RHn1oQ/vn8wvCH65/EpUNUDhOqHYbXn/zulVgWTA4NPBhICNqQ1q7BUlZ9z6i3/Oi52U7AZL2pbw76wTWwrk+WFSYmQflAeXceUQ8+7A/hlAsfCiec+2A44ZwHwvET7gnHnXV3OG7CveG4Cffh8dgJ94Zjxt8djj7zLgzHjLszHk0h/GbsHeHXY+4Ivx57R/gNXt8ZfjXm9vCr0XeG35x5T/jlyNvDpdP+Qa6xaZftI2gjuuc7wgz9WaFbZAZe0y4j6g8d"
    base64 .= "dF6TAD5yQV0NAJIAMgNwsAcwcFx4kAkAZyAbQ4ARIGvwgBBYQAAVEsAZ7d0O+x1OTPhwwjkP4os52DewzMskgAS1/ej63898UGQPFpGOGIhALoU+3m5E0gUgkIFj6u6BZ9Qw73HAty/nutJ8xVePvhG2M2P69IwwfzC+rrY9rR7Fk4AiQ9r+TeCHvyU/+ll8Aa05jO/JkgMJyBBgLlvxGdvsEFb+4Y+hXrFCn7dutcKKS68Iz2/yzvBStRHn5TkB9B4ogLewcuI51A7bpwx+PfdxnYIhDXyWRADlfQAhBCWAEvhJMAL6BHJiJZMe0uAHFvK88Pf4s4tCN2zkQdaHib+xsAsNJ5tgXfqGe19AAaD1B+bnDvzjTU+jResacqYL40I1YFTo7j8yvG3QaAzoHSBJ0LgSwbnD6fUnvnMFloX7AA79IxMAjz8FILuOygiA/qj9QgCfOnISuNdoVcl95boANP3H1bA1tdphNCpptc2podr21FBtd3qoth+Rh+2GUzxMiDUC5DuN8mMZEDc8VO86Nnzi+0RkCPzCzDDcuwLkBQQw5KwgzwZuNng9Hzzw/LDytbWqoEAAW+wH6/3QJ2eydaShVjVwbHjg8bkqCwvEq28BAhgO3ha6/eBpiTte7TKqvfXHzqon3/pMuP6el8KU258NU259KsyYsyz88bonQrX1SWDByYpD20R+u46ph371MqyDJwFp4gEu2Rh87bhbiACgnzGMrrsGnFF3AQFsNzwceRqtxHCL8fwrv74eZM16AatJMu8wrq62+Y965EXseZqJP+7vuGrSZATnDLDg4sZ3pYm8uUgAVVj40U+E+pWFOJiTT5BgZ7CcX/n1CeF59CA2CTMwsAfBJACew5JfHk3t0FffzR5/xqTtb+8RWNyW5gsaQwC3ESgfAqjLkSbzxC1PleXuhjZOwG8muUAIdz40C7flwnJPN5IAWnOwNqHqOyLc9dAMFBZ0vPzB9fX3PB+qnU8P1aBxoXvI"
    base64 .= "eHBrQzecDxobugaNBasPY8JQ9Tuj7h4AYTRbBhoKwNgyEUAIg790OVrxZEXGYXuQAA44V14GApcXvQAcY/McxqeOvAa35ALwIQ8GmHPAIIQC7QKPZVzoGnwmWytKQ4BE9zXAc6M3IwFIDeMgzzh+NihnLN4H4vjiL29gQKaOt7vS4N5lN6B7Th4AywDlsMsZ9b984vywbNUaAkmMYf7CleEdSABj0DqSOz++DcMoqPv+x5gAaB+7egBCALg6g0MhAP9Z7a6BZ7a7BoxpV7ucViP5ARFtd1Ko3vWrMPyiBwNM6nb1GwHLtfyMIBNy5ZGEdzg5XM7bnX149JmXw8Ygk74E+u4BY+ouDhXIZ7vTAryjYHUIzpEA0AOAuridTD7V1ifXIy+kCTjVfbb+7UWLwuz3bxNmVN1hRtfGYQZM5nWB5Sfwz6w2DzOrrvDKwN1CWCVLlzB04b6QWf0Y42u33Y77AwT8EnAowB7A4p/8nNrhvDolAXt0wRuCRrr0LkDxx0E3qev6JSQAnxFDsvgS18lLQND7ewyeKXc+F2CpDzwAmfjpHjS6rgaMqqt+J+Nefuxs7DkkU7y+5U8vhGrnU0I1GPYDgLvHYcCounsQAJnGkbicOHA0uoNgEYAM0DLscFr9iW9fRh0UYhgM8xA7w5iQQYz5xhAB7H92WJy2AhMB0B4GIgAcAoxOy5dsibBd2I4xoWsgEMQZoXvwmNA9mLwduj8aQxeEwWOChO4hYzF0DeFruTfojNAFXs1guDcWQf35n9MmGXH9oR/sMADuXX7jk7ibDkAMbaJ2gQcwsv7Ax88Oy1a+oaBCAtj3HNy/3z1oHLnzg8a1K5DHgDPC/aZPiADIEl91y9MBPCvxACBP18Ax7a4Bo9td/c/AUPUfBWXU1cDRaJ1PI1c7DD74wlBte3KoiPCYhEGOZ9TVLqeEt+9+Rrj2DtrQI+HPj88OOx50dqh2ODVAeWT1R0F/Ezn2GxPe85GJYeES6LuA"
    base64 .= "70oUCKANwzYiLdKV6kMn1iMvwGEH66ns/IxhyVG/RtCC2/8SW+5ZEHRdf6MwY/0+Yc1Dj7Cy4lohTuYJPuTvtYsvwWHC9GoTHUYgAVgP4NgTqR0WYzLX4zGVYa6XIUHyHJo/DKIEsGDdJu12+0VIoMB2Lrz1ArJjliZ/McHmB4FedsOTodrxNOpAHALA8Yy66j+i7hpwSvjrP8jaqNvH1uaOP78Uql0g35jQjQAHC68KoAqOSjSAlLB74Oh214BRNYRq+1PqT34Hx4YRVqPgTTUYs3eB0g4a21YC6Duqfv/+Z4dFS9NGFCEBfRnoe1fgDDtOXg5m8kBAjyawDhoNzxfwmsFMhCVtPoPSGgKgAFbegh+GM0wAUu62J4fP/Bg9GZWvfctSPC2coNsegEJDFJokGwez5PUHPjqhQAATa/SeBo/DOQ0kAABufyAANwRgV5wIAPoE8hD4uwee0eoeOKpFssdrctFxl95p4eTzaHx/3pWPhGorIICz4LnrrgGjkcy7BgApn0G7OQeeFT78jWvC4b+5LnzkG1eE9QaOCNXOw0l3+o+kvgcvAAlyTKj+5dhw9Pi7sXzxVFkg4au/uYEIYCC0k4kK2zYSCWDEBegBIHpx1AE7/KbPCHM2eSdu2gF3H5b17Ph9TrUJuv5Lf/oL/Hhbi8ZGMgTAgGsXoHPz58eFfQeGWdXbsnkEHEowAQDRrLwCJ6oz3HgcYSiAPcOdwyjHdSaAGOPGdR2e1yEAMgoUCAXklXW0/D64jxuAgP8w9Um0YmSdR9XdA6gjwVJ0Dxwe/vbPeUbZ0trxnX+ZTvvAB44OoFRCAuTuA7jIgqDFZ+uDJADXQADb/kf9ye+gB4BENuiQ38NaMkzesUIQCQgBiAdAn4vG9ut4ct8j/hiq955AY/ttToGlyBrH7NucHKoPnRCqD51IY9ytT6YA8Xh9Uqg+dDK4nJAvBUx3UrreFo5Q1okcTgjVVhCODdXmvwgf/dbvjYycq8gE"
    base64 .= "cOXNQACnhC4eaonVg+W5LT96Vli20g0B9j2bhk+DzmyvJx4AEEDfEeFPj5IHAM8vhAjXk2AIsD2SMnoODHgiACRhjINhBA7Hqg8dE06ceBfmfWNNOww67GqcK0HvCPq/P5E5DIMqWBWCIdJOw0O1zUlENAN4KAReRb8RdVf/EUQaQIzbnRS2/uiZYcmy9G4IyYMs8NdgJyDMAXBfo5cyADwUJgAaAqD4AEhwvuzoE3ApD8AuS36yjEcrABuEWW9/dwiv6EYpDfACUM8rC8Mbf304LD19VFjwoe3DfNw0tAkCnkgAzmkicUa1fnhpiw+EFs0hpP6UvnWYUwyK5+fvm7xMDEjcva0CbFzX9QuWABLQewe8qyhZI8deIJg/TIUNKtARCE4MSAADYBgwMjz0BFobykMkhAK97QHwAJD9kQDIqpDlrXY5ta4+eFxdbXViXW1zIioGuocmVNueXB/IBNBq13HgIb8L1U4jkAC60QOAMK5d9R1Zb7n/RCEAIjF+5ZZIIIaLJj8RfnTabeGnI28PR0kYdUc4atTt4SfDbwk/Pu3m8OPTbw0/GX5b+OmI28KPh9+K13CEuJ9wnJz/ZAScw304vz38ZORt4ceY5hYs7yen3xJ+dNpN4Uen3hCOPO66cPFkXSfPXH/jcoargAC2OzmAXGl4MhY9HVgF+MDHJ4Tlq5IH8PKiVeGdHzkHCWA99AAgjCEC2HV4fe8jsyyoEgHcCnMA4s2NbXcDiYIXIP2KBD8KCJmGAFsfH04+N70r8cjTr4QN+w0PMObvHjgK+tXMg8CcxZjQNWBU6Oo/ko7gVYG1Z68O4roHjgzV9ieFDXY9Ldz/KBoP/UiM6B78ffVXU4FY2Tu0bQQCOKEeRZOANKwCElixMsz90C5hZvU2s96fjrMxbsMw/d1bhZe//r3wyuHfCi8f+tUw7zOHhHn7Hxhe7j80zH/vVjhseA7d/g1wvZ+Ig4BPcwE0pIChwaunjiA5Z+P/HHvy"
    base64 .= "TN4ryIyyWH0zNBTvjQngugYBrFuwIM0BSKGukmJlvcRBQ/zY9LLr/wGKSQQAbuKgMW0EMRBA39PDvX9DZTPlkAs37W54d5zGfjK+x7DLKfWHPjo2HDXi5vCzUXeGL/zsWlRa8Cigc3UIsO1J9YHfwU+CoQcw8ODfgnWhMS9afwrVriPb799/vBIAt0WXo2ROgm+pMv8vDvoHiuCHZPCHHsB2p4Arjc+PQBw4ul3tMrz+l0+eHZabSUAYM7/7gPOJAAaNbndjGNNG0PYdUd/zN3pzDZ6fXkHmSUAgAPgiEI7FwfqzHNFDG1lXfYfX1TYn1NXWR9fVdseF6r3HhmPPfgDzyth80q1PhQ36nUpeIa/q4PAHPDvoX+jD/sMpDBiJ8yowL4JuPw6JTgqbDDwd9IPkgQCmSVFDAOGrv5oCngQYA7T85CEmAjjjYvIA+J2PsPr6G8LMqjtf69elO9rPD0t/AF4AOMzuQ3iWjwBocPdhzwDtCNyMPAfcLyATieAFbIRj/6WfOTjEnh7sENL7Mp5KQG8EiUcDqnMDlgCmNAmAJgHx58GlINzgIw3R4YDcc8tPvjHyJRVHANfe/nSotj8BOpiUBS3O6LqCyZ8dTwo33YfvAVB6WsnFjvnd1MdRoWGsSAoNijGyrrY9sT7059eoMj/0xJxQ7XgKuojdME5EEoB0J9WfJALATh548CVIAGS5xrTXo3kAJID37XtmvXCxfRmlAUBsYyHuf0Uo/IncqbPhD3fpwbAECKD/SCCANoRql9Nr2G5thwDwteR3H3BhqPrBMGxUe72BoxIB9BtVMynjcEy+QQDXk257lt4G7I+TrW0hdQRu/5H15nuNq/f92u/CXl86N+z1pQvCXl+4KPx+yj/Qc9ExOuzse2J+6Pe534XqgyeEagcgrZE4Z0LzOTDeH1F39QMCgL0DY0LVf1Sotj85VFsdF4YefLG8q5CthCSdI/054jdTiQDg2Yznibqx1fH1qAtpbgJd"
    base64 .= "5xjjou//MMzEN/dgmY436+h+fvNiDwYC80s4kQdHGuMLUcje/+ld6aWgOdVGOLyAFYQl3/tRCGvWFl1/8WRkXG832sE5EoLDXmEODidEhQDqup785gRQ+iUZrhytjndDTFpppO0QSAt/d/xlJrny0AloNWSiCKz0ieGPN+Drvbq7UAhgzCUP4Yc9cfIHFJosAsws1989lbbfQrjtzy+GaqdTahjbUVoYKw6vq+1Oqg/8NhMAvA3IBABWCxRXJg2rXUcgASxaQgTQ6mmHcy79Szhh4r3h1Av+Ek489/5w/MR7wwkT7wknwvFsCPdh3HET7gnHT7g7bf45655w7Fl3h2PHwzlsBrqH00C4Nxw/ka7h3rHj7wrHwqag8XdTngmSF473YvoTz/kThuNhQ9FZd4djxt8VRl78l7DqtbVEA/zjFkgAsAogHgB6Q6T01U6n4xzA0uXp89pIAPufH6q+BI71Bp7RXk8JYGS4lz0ABH8rbemdDK8DwxIflN9/FFrVbpx3GVVXO55aDz3kIlhFpXpwXo2Uud1Ky8r8F1atXhvOuOiB0P/TE0O182mh+tDxofrQcTAXght1qm0gDuZQjgvd/U4Pux/623DulY+ENfzNwQwEuAqVAATlf+3X4AGcCCSClh8JAPVjeF1tdWwigBBiq2dtnDdw9zCj6mJXnzfsMHhpCZCCeAVpjiDt9adtvn3CHH4JCHYCwmYi8BBmVRuEJQf+a1hzJ09auok/HxRrYngt3pwHKPeUOOTjKGkO4MoSAWxQ1zVOAvpZfd+A7JrTZHkMY0kcBPj7x/OLw3rwmilO3kEngOLAmB1csVPrUZfQt9nkU1eibD8b86cA99ESSIA8W/9HfRLPLEO44y8wV3A6Wi70ANh6VNudGA789qUEangZCAngdLAw7ApSqHYe3t7yI2fqJ8Hgldlt9hsdqnf9IqAS4qQdTMwdH6qtYcIPA7qRGLbiQNeUJqVjxYa8J9LkFgSbRuK2gft2"
    base64 .= "MpEnESHf1seHaqtjQvWB43AfxIJF9JFU8bbg74ob/gHpAMCwJwKerdU1YFSr2um09vv2HR0W8/NBeHnRyvCufeCT3iNgRYNIGecARtbVzieFu/46HdOJGymkPPk2mAQ8OaShFoCfZterHU+rB37u/NDTI28dojUmAhAdSt6hDq1gq/hDj88L4y55IHz72Cnh8z+6Knz+qKnhy7++Ofx0xO3hnMsfDo89/TLjmv5UL/W7fcbrZAI4/FeTAwxHugaQrnXDsf/pdVf/0+rqg78MI867F+uHhqydMTPM3Oz9+JYfAt7t2JPNO+TewwoBBPgOALj86yFxwJo+uPYwsw+gn1N1h9nv/Jcwd+/9w5Jjjgur//ow1sV1Ko5ELh7MaO0NliQuPbslwDyv3U3JBPD7EgF0hRAepX0A5P5nlZm9+bax9r4nibxTSDHhxyTeA9ZmV+gEM77rPwL20tffOuFmUjYmAJl5xy/xbnd63d3/9Lq7HxxpFrja6uj60utw/zSGOx+aTh4GzBILUUA6QwBQ7KAv/hbmFLgNZBXgWO18Wr3l/mcpAQARDfkCpD0NFD10DYQVjBGhewAdu/oPD6BE0C5QqO4B8jxAUMODDRWmPZ0ClDUIJrYgwCTXCAxY7oDhWE43lD+IJrqwTgkQB+PfvsPDO/caha/zyvPLKOGqG58I1YeOhnmVuqvfSLB2TACntt+394h6ybJEAPMXLg/v3GsELLPiZCFN5I1uQ95q+1+HOx7E3ZmNgHVsc2zA2Xj04niCDQhgp1Pr/p89D3/gA/szraY0jUcL9aVR/psE1jECPBmcXGft5q3Df3UteQD9QbawegBEAP1yWqg+cFQYffH9WvbrD/45vGRe3pF1eiABPOdXf2etv0WYsfl7w8wt3h9mveuDYfYHtguzt981zB20W1iw/yfDwi99NSz++W/Cq+deEF6/6+7QXrBAeQuoCaZS6LGp4tT2HGuAo4Jbb54zx6IN4gEIcTMBnKnY"
    base64 .= "FwKAP/jV0HwOwAHeVOQJQBvi2cg0kDotxN2+9DtYoyarIa56PwRpPfBz5/EkE7YXj6+ueD1s+bFzAdjI4AB+GAJUu55aVzueUP+Ft6pCuBM8gJ1OC9Wup9ddqPxEArBMdOB3HAHs8B80lOg3HJag2hCqnU+tt9x/gm4Fhg9gDMUlQwAmAxVBfFroHgBAHh66+p1WUyBygiMGVLbhoRvS9zstdPU7FY9wTUBPwMe0EPqdhgHLIkUNUAbUg2XhRBiMhYkA3rHH8DBnAXyqGxVJ5XDzvc8FIEeQUVff09tdfYe3u/uNbFU7nNp+/z4j655W+h7A66+vCe/aa1QNQyf1yvqNaKN8t/1V+NNDtCEHrPOCxavCvFfo+wuXXw/faTgOPYD1cFmXvCmca9jhlHrA587T7w54XSGL1tgso23qFFSZ7fDSuPw2IDHYIcDWJ9VdfU8l+YIBgRWE/uDV/TLc9kDadPTaDTfgG3zo1stbe42397rC0l8eE1pz54TW3Lmh9fLLob14SYDVg7AWx/ONtnPA/wAH8OwteXKI7zT77/HkSVSOBnvoaaU0+jIW4DvW9dEZAQgJtNvtc3AIkFXYrFyJwRBEg5kKjYYAf9887kZY36bJPBw/AgGcXle7/Ee93o5Hh0efFECTWzjt7mdCtc0xaGmINEYguKsdTq7/Zf9xYYWZ0b4D5gB2OKlOBEAh8wBgDuALF4H7mg0pgFiQAA44S9eT16zpCYM/C79XcDItR/UfEbr6IejJ+gN42dvohnL6noZKhkeIA5BDur6nha6+QADgBQDgIR8QCRCEkNqIdlc/AKolEU4LAQljVOiGybABI3FfxDv3PjMuWLQSH//W+54PV97wT5xo/cXoO2FCra52hfacUnftelq7u+/pSHBv33NsfdHkx8OkW58MV9/yZDjv6kfDpnvAZ7xAZsMxHRzJezi93vuIy8LHvzcp9P38JeEdA04Ovz7jRpTN1bTXQPqx3d0P24+eEPTB"
    base64 .= "oM8LAbi9CgWdePifC+K3jpkWvnXclHDEbyaHrx9zXfjW8Tfh8bB/vyp88fu/C/c/rNvE1bPsTdd4pEIEAB7Ah44HEq67oS/AIxt0Rqi2Oins9dVLsJ34slOMYcXvf48TgOT+J6uv5+gZVGH5xPOwAgE7DzjwiIFsGJMW7tmQtylVuVtvrIlLjj0hLjvhZCIGJYHCM9nnLHncxjC7ITi3QX8Y5LAiAdR1/UtLANkwwFRSqrjRMHdP3DT4u+Tax3Asi5NTMKFngFN98Dc1zNgKoCHsf8SlMvmDnoIE6NCDj6JXfIXpiQBOZMVPYKy2PSF88lv46SX+IEgiALS8OFcwAq3glvuNC4tfpUnAnp467PzRUaF6789Ctf2JFLY7gQJenwRzDkROABgEzyl1N4AO2gtA3QVe5jkuQBswPeTb9lh0n2F3IxALyAAIQEEE7YblsV1OoTwwOw4BzrH+Y8HCh42HnRFf4c+XDf78BaF6928wnggLl1ZZBqdwmcNxxx/OL3zwV6H64NF1tc2p+BJTd7+Rddeup7chdPeFdtB+CvB+cEIR6n3nj8IvR9AXdybDKsD2YE2BQIm8xBuqtj8RCWAteQBOF9JRdOL3054M1RY/D9VWv6b2Q/vgpSjYFPXBX4eqzzfDxVf2/tkuKS+L441AX/7ZVaF6/69CtfPJodoJ5H80Xm/7sXPCM9PNb0zEGJZfeFEiALMMSARAqwAwxl82YowSQAJ6HjS+Te8H4HCH9brnxRfDvH0OiP+sqrj4mJOwnbLt12JMzjPD7LEnQ3QXx/lp92YI62KMEHazw389abfbn8sJwDGLX/rDYF4G4jSax6Sz7tisectCn2HwSez/r70ngbarKPImOO7bDDJZIQIi+QlJCKKgiHMYweMxICCiIyp4xoVJyCf79gkhyQ8fBEFWwYOgIMaEKEJ+QogYIy5zcA1oNAQMoLIGoiQxy/vvVv85tfWtrtvvBxjHbbzn1Lv39lJdXV1VXb3c"
    base64 .= "fl3Qf8Sisv+IzrI/uajnN2lWdngXnDl/JXzjm+vhQ9OX8+lBh1wA/UcsROvNvT8eCLFfR/yXHBlL8RAAPYDhKPTSE6MBGDanPO6M66MBGCMeAJbPvff5ZIiKg84rBx51EegqAFb5fZ/6Ehx0TBccMu4yGHX85TDqeLxfBqNOuBzGnnwVDHgH/vUXGoDzm/3aFjW5t0WFo54XBhx9MaXD/e+jT7waRo67FEa+52IYffyl8Bo86aiNPARUwGb/kdiTikE8eC7sfUQnjDnxckBlGnPSNTDmvVfCqOMvJUA8x5z+RdgiS3pv/8gNgCspxYj54m2g12EN4fyyoHsn75VAF5+HCNjzczoyAIuaWBdcx2dj28WeS9sCKAaeDdMv6Kby6EzAAztB8vMwg+qBHhd7AHwgiGyoMvJA25fNZ+I3feNengQ95ALoN6KL6KE5CL5DMagdrl8if95RMwCZjkhAJgHD+HNvg9cd1gmDjv407Ht0F4wedwlMXtRNuyAFpQw5Azx70800cUez/4kB4Gc1AM+c/gnJKz09Krn8VwMrf2IY2GsR5d9+82J4bJ+BtJV4U/+XwI57fixDA0O/0SdCpmGmh08mAjP5RIfjCkBZllu2bdv2usQA6BVCOLgsSxyWJOcC1gyBeY6QYX4OsPIIJ09cSttbsbfoP2Ihur04UYVrs7I9c3ZZ7Du1LIbNpU1CNEzA8duI81iQ37gABh5zWVzOUuPCBuAcGk70o7RsCIphs8pjT7+OlRpPBT75Wtw+yt4Hjd153F0cNK8c+LbKACDNuxpl2LGrJ6CbyNCUO49vp110FxSDZ7PykCKwF4DlF4MnQ+dVvP0VVxQwz46dDcKBbXrS+K/QFl8eMrAHQJOcI8kbggmd3NvubvTQjDoqFPaqiAe9E92Ug/C2D1xNngYpKxoAMgTS85PyK08wTA2DDBFinDMI6M2MXAD9Cd9CKIbOovMKsLzFK3Cp8Vwgo9K2oNlvxMJmv5GdTaL9"
    base64 .= "gI5yzHuvSv8XwHyvwM/WAPyMV0J0m6+hq8B22W8mfHEZ74BMcaBcacfkhhq0KYjH2s9u3UXLnXjQC66AiGFioRFcKkPbVt8Fv8JjuuJpP3zn3p89gIeKf4JHBg6D5jN8eG1lBKovJmMYKiDVMoTy8cfhiQ99FH5JqwR7wW+LfvDY8NFQ8rxBPDGKO9xUd3QlwCu9NYjaUZt8TEsZJwB/oPpeMwCyFEgfBNmCE+QZNyu6GkpI3QLZZ6rnXfhxz34zoWhD4Tq/uReOfdEA0AQUCh/2nvNEKBdST8CCOR/6tc2DYuAUWHANnwSk2o/PNAQ4sKMsYl7uiesG4PNkABAneiDaS+K8AnoAm9kAEN2ZKyodwpQL74Ri8AxWAuo9EVCR5pXFwLPLS26olinVY9T3901AAzBLetHzafyN3gNCMXQmtHfxqojJ60jgF3SB3vr+K3hYMYJ6ZfEA1BOSYUk0BPgs8yQUX4XRcEQNAE5asicBxchOKPadCzM/w2vXX7kdVxqmo8cRJxq17mwArkRDRQSy3Pi5gMoA8LLlubJ60yWe1PwmGQDCNw8WL9c/RIkudorPeQb6jnLn24xZltJErncIYfemTfDrV+xDW31V8a03oMuBuMT39OQZESd9BkyAy240TxnnB/Bt6xeuD78ZMozyPUAbhl4lOKZJflcfqzcZfcpB7LQrHHE4IgbgYlX+mgHAC6D5ZTUAGeVleC7PLUCtIlb41LOXQjG4A/rjBhJyf7uaOBSIAtnmeqyRPHFW7DcNhhy1iP4azBhfauRV370fx8dlQXlV+M+j7ajHnfEFESDxAPafK8MP4yK/YW456KiLdRlQ6pUaPem9tMuAM+etgGLwTJpoYy+APQA0QsWQyYBzHtrA1NMQzWwITzkLPaEOHgIgDcMXxjkE9AwmdvEhoyRC+pm1Lq2SWxhdQzjilM/xPMOIBVCgwqLrjHdx9TlsARRtSBv+gQjGd0LRtpDnGg4+jyZBcSm0eCPO"
    base64 .= "N+BYWTbk6AdJr2yH9oV88vHNt60DXENn3p1PwwauO64edJRjTrgCvZVoAKj+icLxtl28aOPSsHnAnocMpYgXLAfoaSxdWfvXH9Pp1GXNASsCaqh0zqKaFK+eLE3CQRkeO/IdNNPPvb3sBSDFxzP/dD/Ay+icgD8s6ATYXi2rWig3PwXbb7wRHn/LW0XxXyRLi7xjcEPxEtj5w5+QIHkPxuqT97BxbGq9gUi75qvyCr/4MJAQwrg+DUDZaHyULIVFbIhIrJFsPbWEeUKJWGuZ+E7MeXLLH+GAY6/EXoXHmtzDJz03Pke3H2ducZfYgbNg5d28Ni0H5ZMwsQHYQPFoADAf50UDMKt818fEAKAHcNI1ZABQWLVnJKUjA/DpaABIwFTxiLkVX+JxU1O/BvgxEikCGgEtExXtgNlw62o65kyFTuwV531/OxqAOaxEbTJbT+40egCzoL2LlY2UxfEav1qhO+19b4ZDx10CxcDpMlHZIROPCB0ycYhh+NyBXhIOlQC3XxfDz4W9Rs6DF49aAK88rAv2PvIiGHT0RXDgOy+GQ0+4HN7xkevhlLOXQfuiVeGia78dfiRfbNIy4H4z0IjI8qdx2/efU2Le3Xv4e3DpnQMdY44TwzgnQZ4U8pF5iW2Jnsatq/mgDwfP92qZT3ef4vXsxZfQH3jotl87/tdNQTgpuEn28j984Eh48sx22HbF1bD9qmthy7kL4dET3w+bBgyLfwaC3w3wJ8W8jwDzPTbufZEWdP+zPbwLY4PvPHHVS0mrcewB6PgfNm/dunXvPg1ACGFQWZbbeENQhhhvdexzNAxWYdxYptpiTA1x74Yn4PX/dgkUQzq4J2pjF59czkNwQw+6n/OhaMMdcDOh//AFcMM3dOKvOu8McWNYZQBQoRMDANEDIAPwOfomgd1bNAI4Q76QFGLQURfC07wKEOnmHjftadQDeM+nbkbhNa409lrz0HWlIc73fpz5mk7ynjJxiRgAVn4GMQBD"
    base64 .= "ZsQhABuiahLWD8Pw/fs/3AQr12yA1d99EFbf/QDcefcDdNfnVd/ZSPe7vvcgrPnvX8Paex6C7/3kEUCFXverJ2D9A0/Brx/ZQhNjTz2zPWzdvkvH8DmFga+g0r4evZdqCMXGVAzAey/H/JS4opUNqvUE8PoyDif2nSPDicrokzdBQ7gpMHnRbbDq7gdh5doHYOXajYDLnnhf8e37Q/eaDaH7WxtC9xoMux/uWLuR7ivWbAAMX7Hm/rDi2xsQoHvNBlix5n5Y8e2NsGLNr0L3Xb8M9214MnoDWNmeJ54Iv9l7Xz6yW70ANyGoB3rgvn/s2fnAUFR0Pg0Yt/xuLF5M3whgOvoAiPLh/wEU8Mi/DIDdGx+g8ir9SHWIO7e0nenu9crkte+SnwxAswmLvb5nL4ByeWUAzGYgi9wqvVF2S2z0GLzAMuGsCHgm3ZNb4YOoCMOmQrHPRHIri9fPpM9E8Zv2Yggu2bTDyHd9Bu78wSYRv/p4D6877t4AxQEzoRg+TwwJAm7fnakGAA8EAZygwt6Q1uJpjR7Hup1kAAa+7QLY/My2RHArxWMXkZ6x6SDAkadeB7jPIHovOP/Qdi7gNtqXju2CBx+hiaLYYNL5Uy1OOWsxFENxEnB+2W/4AnJ7+7ctbOI4vRg8A87q5DX3yO9sG/DQihnD3HmB0OfFbcfygOmX3rGeJgHVAJARJcWdR8uUY8kA+CFASr+evPPlW3+GS5JQTVSK4bbDuNdPBzTkyGvyZHC+Yxgup86Su8CwmQzonSBgHguYntLitwYzoXjtBDh14leITjqWXeq75eLPyhl+Zr8/9fqV4lf7/s1zv1dx+n588g//OQjmezl9G0AnDL12b9i59rspb3RiFPkr+pMYAL8Kp7olnYNtH8tjjJdh/ale15NLXYIQwgdkwiDOBXjlt5D0+BlBJaJVUF1eK7jf/9EmmHXhSnjXGdfD6OM/C6PGXQ5vPvUG+Nis22FJ933wxx0sTHHc5wCv"
    base64 .= "VWgA9p9Bbi0qIRsA3Es/HY47/fNUFpKBE1RkAFD5aZeeTHQdNBcGvvV8eOpp3FyTuq5Me9Jz0R9sHHAsHlNFBgDYAND8AxQHzoH9jvk0bP2jfKxj8Oge9feNv5lm1qPxQCOAk1/oQQyaChMWyvl/SkfGCFR4qzXk+oSbzL/I34vJfwvW2qrWq9hwaUM1AMvwWwD8QjOZSBQDsP8sOPSEy6IB0NltrLc9y5DC8DPxW38KxaApECdvkYfER/YCyBMYPo/ale/z5a6A7xJ2MBrfuQzDFXioU+UXXDgXMmgq/Mekm6s2Ihpp2QZ+N+4kdvH19B6j/PSnH2aFQL/4Q+A9A9jj47f+/Dnwg/J3YL85ZDTs/uk6kcWKD9wWqshGwek9fbaGAY0F5bfpjI7IkP5R/Pcvr/PJpQZAvgzM/0uQFKDE6h6ARJCcwYhxXtgEaGhc2QESeBw77tjRwPikd+I8dQMgQikGYCY1fr/hOKZET+BcKPadCsd++BrCgxN4o0+4gjfj4JCDl8vYUBzUAQOPXASbnQGo6lCViXQ9/Ogf4BVvupA2l5DBUaODgrXvNHjHh64S2lOapUpw8n/dxD0frrFX8x8stAMmQfsi9gByBsAaU29Y41yFWSP3RoHjTK+iRtoaWBJEh1vqjif+0rl+aDxx/kKUnz2AmTBm3GeTZUCWiQq3loPXku515OWR4Sb+cbv1a9M2RMA2PUcAn4XfEebSUBHjCwF9pjxtCCoXCudAMXASnDZ1MTcTT9JweyPd27bB4+NOpG/+6QQg1/vHoYGc94+KXh0dht/94/2lMgH4Ytg8fmIof/+HRLYqXlv9yBnnVMe8TNjhsAXpzC/1+l677MRAs9m8wBoAGnOoNxAJYQNQI9QSJnE5wjyoVUsv8484RjA9PjUgd/IqABQHY6OjUKDgnAPF0EnwztN46yYagDEnXMmuIC4pkvDIUOGgDhhwRGfNA4iz7Wl5cPcPH4LiDXOo94lCiwJ28DlQ"
    base64 .= "/Gs7fGou7WqMeTS/9wDIAND8BwLuAJwHxYCzob1TTwDmGf/Y8Ia33rD6D7k4jT57I1DP7yGHD2laikeC7U/7AIhmNqJ4x2PQZ8Po91ya3QloQXfqrd/4BPRHnh2EBmA+bvpiXpCiiwJTm7ICo4Gk9pVeXcNjHOIi6CCIRkONBN7pHQ1AO5w2lYcAVDE9r0BksWz2wNOzz4FHXoqnAONhHziTz2cAJPMCAuwl4Pn/PBfw0F4vg8dOOCns/O4PGD/i1L0HkceVnmhYIuNW7zLtoR0u5rH6iHt6UHgajcZor+/ZKw4Ddu3aHwB2RSNg//0nJzAikD7Ovvs4dXe40vVePfY+pmxmisdTGY5Vd28INFbExkeXEBUchWDoJDj2I9eSMjXx34lwDgDHgOoWUs8tBuDIRYkBsA1lAXFdd8uPoBgyVeYcRIGHd0DxxtlQ7PMpuG5J+ocTsc7yldr7J34VVxDYAJD7ioIp7umAydDOcwD1YU+Nl/XG57KkPBKa6jNTL3jRoNj8MllHaYzQKa+X4EYg/DQZlZ88KfRieOIThwCHvPti2MVfA2bavgLdrTehcyWNx3E4xXsZkCfozrMSs0KLax/BhKm7H8OxHWxeAUojXgIagCEz4LQZy1g5dSJQ/taOaKSYEBq/WB+emdAOD+/7BjntR/8CPAU6DejFr4ZHxx4BW+bMhV0/+algEPc21t2t7Pi20DayhjrTFkn+NK/u/qvOAHw+FwBcxwicYBAYAmtxdbffzyEkeTLfD/j8ewL1ALrX/DIU+7SHYhguf83lveVDJkGx9yQ4+oM0BIDG7ibs/+8XQfHas8n9w56W7oMmQ7HP2fCyUfNwJyDhS+hxtCCu02csheLlZ0IxeBpuBuL7oElQvG48FIMnwM/vfyzBo4IVTxg+4wtQvAzzzxBaJkIxoJ3hJZ+Aj59DR4BHwbSCYHuL5w1Jj5LxJkxdUyHjO140bn/VeCgGTefx+2CEqezKv+aTsN/bF8jn"
    base64 .= "wKpUFY7KEMUFkYB7Bto7u+HVhy6U8xFm83cAQ6YwDJ0aiqHTEaAYMo0NL5aHd47n7xvwefAkgclp/iHTBDDtVCiGzYBi76lwyqSlVTtJHaGJ/2vJz+Resw6H5h9+DzvXroWtV10Nz0yfDZvPaoenJkyEzVNnwO8/cwlsv2UZNNavx0kWzcLDCcNPL+8esortwzSt8pLSGRwy+dfT0/M2r9vP6QohoBewvbc3JF8I8rMUShM6+lz1Uja9EmhB45MeqVZGPo/2TPpM+cWlevTJZ8MtK38Rbvvm/eG2b24It676BQJ8bdV6+J4cbokHgnRcuhpOn7IU/nPmUvg4wuxl8Mk5y+CTs5eFWRfdGba5iTsPUh4suGw1fODMG8Npk5eG0ybfEj48ZSl8ePIS+OCEm2F610o6glxp0yUwBO0Mvrjsx9A+7zaYcuEqmNLVDVO6lsO0C1fCtAtXwOQFt8HyNb+KdOxR4S3PIl/rYXrXnoXAf3RiDYxdftQeEiD8+OePhk/O+jqMn7ccJsy/Hc5acDtMXHAbTJz/dRjfcQtccO0a2rWHaQm/dV3Vu9MJQeYJXQ//7vdhxbc2hMXL7w1f7b43fHX5ughLVtwXbln587B0xX38LvGLKe5eDIcly++Fxbf/DBYv/xksWb4OYrrue8OS7vvC0u776H1J97qw7I71cMuKX8A9635b8dkONdXwEg+4Ddlc0aWPWcBZKZs/1rnWRn20o4Fc+1NYLT0bdxn73+71+nldZVnOFUSEXMeDWIBunIjhdIZgVQlPMOfxxKbx8d0Kq3mujAAzlBpGXXQjRJmLGkW3gZmGanGpgXHuWGw0jt/TRXyL+aNgVfsBMoJTow3P0yH+Vorp6WJaM3wU8IKjkOV5No3Emc0qtpoZuoXfxpWWtvL4LXDT/GUuppGHS1HePV/0GeMzdbHzJYnsOwX2HjHnrcsZgZdBuldhvm1xXk6++sMlmEO8Tj+vS44L/6WdELQCURO2VisA"
    base64 .= "nkhX2VqFHc5cI9iK9yVYKoD0NTZvB43hvCylPbTPZ+iMeSpvw7/TGjKXwy5+TKObXyrchNf2Bq4eqjjJ3IipN32mGHmQ0pjF694VVDAjfz2vFXJhVf2rVQoTnnuO8hF7VElj+FnLJ9/Q18KFtwxCS/Kc0pSmr/Jp20Se12RTy09lxNPR14oLgeDyYTXZzvFa2574J2l8OoNbOu0LvD6/oKu3t/dYRKhfCTJkenMRShbudFxfS5sDIxwWXy6dhmfjCfwEi6ZPha6mZKYM/1wTLNuYbm3bg9bL80HLrgmGEdYYZowQ3TOTkx6/rYdXCnpXryEzsRpxujw+PtZBh4KGZpUFfm/Rbr7uvg6t0knaql5GXjLtV9FX5W/1XOv5HWjayuPNxEe5Me3UB06PO/ec438CsucfP+rDztvr8gu+AGBJ3QvwhTths72qCMIeK2DxK77YgH2kyYAvq2oEE57kZ+taayy5xw0XVuiSOtZpoPR+HG7LzHgeleBYHhqPQXDEnjTLA8f7Wvwe4jydsb4t8kVDwgKfhld89G1SwxNBeKD19wpmeIHtonhr+I3iqMxSGqqfz6N0WllRmjFOe3AnIwZXhS+VHYVg+doXPyytwodIt4R5HZTRLappb2g2j/M6/L+6Qgj7AMDDiNwX7CtJIO4wE59JJ72hV+ocTnbD0sMPLDO0gRM30jZujj4DuiGGaTLhnsGm8WwclmvfkU7FE3mg+W3ZNaGp8qfpWjd6TZiMl7HHuvv6aZjwukaH4bWmq+FqUR7yiLa3Oi8oqY/yzLr7Ro7SclKFjmk0zNPh6U14XvdMYn6Px7VVDLMKmskT6ZLnpJxWeQiEX5k0jo74yW+z2aRPfv/kV09Pz5txT0HWCFgwpwrrWDVhgHlXsC5XDnfSyC1w1MpI4jJhEm4FXcuONOTKsGFYv6QXz6S37wkeFx+f62XU8hsFRVoTHnvPS4TIb8GltMYtJuWM4a6uTnFteT7et3fE6epR47XD"
    base64 .= "aduRjWqeDxrv8Xr6fHzOwLXidRVfPZNM2vkgXRHLTIZrHstfrwsUhs+Obk2XrOhYnEyTrvl/p7e3dy+vu3+yqyzLj5GLAUD/H9Cq8ZJ3Hy6MUEFJGsI0TrYXaiEgLeNa4FeohCFDqyh35Ya6NIbW+O7rqmla0ObTUZkmTVLHFrTbeJu3JuiRPjE+IlRR8JQPGZoVPM/7qgu1sZmnqCmmvQsQrZlvRmz+1OA6ZcrR4uuh78ZjTGjUcnwej1fLj4ZV62PySVouQ+oouAg/eo+axsgqprG8pWfpMKzRVnw06VeWj+3YsWOo19k/+dVsNrtklrH+ybB7VyL13TK4VlEPHreBPg2Pi+/LANSgBV5tJIu7ZpFt3TStE6SsITCQCLPDpc+eh1W5Tni98TOKn3gqLXgSDUiLeISEXsVl0rdUeh9mnhVnrZ4mT4131kORfLV2N7gUv0+T8N4rsk3jhngVpPzXe8RJ5VbpWw41JG+tEyQjwKCHfYou7n7BG35eyAXQ/Hw0Aq4CvtdWJkVmaCO6SquyJEzz4MNdw0ZcOcZquT6fefbC7vFYQ6Dh0YJ72jN0JdAXbd7Km3yJkNbwWS+gUgTfJtYAVHWUd4qz4PPWBb/GU49bFa6PeILn8F5rA33P8FPBtktN8U0eXw/lpeW551eKw79XdHie+fg+0yUQ86jy45edJ3kd/T+/mnJ8GJR1T6DWsM8Dso0jlc7hzQqEhvnwTJht4Bp++x4b3hkPxWHS1vDkcPg4AzrLbQW3T8jUqZamBajhZRyoHLbO9bTZujnPxBt3yvscwzz4MlU++qpjorQWLI0+zqbxYTnooy1b8aIyJBl8BjCdXd3IGWKa7udx/4e9bv7ZLgC4keYEgtsu7Bu3VS9m4n0Y7chSfA5XklfLc4z36SrLLWl8mTZvX2E+3Jfj0+Xe5a40+brreM+m8XljXMb9tWlaupm+/EwPmJTl62agFR+T9mgBlfHh9Hs0Cn3GmzibztTTlufj"
    base64 .= "LC777uP2CJ7GpIw98yTykNL5+QDe4y/7cs7wOvlnvwDgc2SK8NNDc1qr9szaoK0aNstcqrxhZGSGZ2YLI6FhrcJdWE3JWkGOHovHKokTZl+mz5+LzyqE5akNF8jyU/LlcGTjCfJ1RPB5dbLPhyfgeEZptR46hJJ3K/A2v+VtxJGpc/QS7Dl77u5553HsEVrV1YQnXiHFZcpphUdx0LmXfICLLvSHEPDfYE70uvgXu8qy7DAuCREbG9w1YsKgTIVVGDxzcrO/ORxZIfE0mLJqDWDoTsqQMKVP80Zh83hcWbVwW3ZOIfekUHsAz5/nYpgSfthnfXfPlveRRyaNbUdfl0Qx7bNJk/DJ4NCyLL1xJUP2CLT0xNSwOiOAOKldzbvGxXIMnb7uvn6RZotbXX9HT63eKcRvR2jIDfC7np6eo7wO/sUvPHMMAOhAUbucZJWlxiB5rglhJk2rvBZqeX06Hy93v3auNMd9DK1wCKjQZIXA3L0RS9J5sDjl3fdaHmrlK27zbpWylk7LIcFFReHwWD9fnsejPblP5/hgcdbS6HyPpne8iHvzc/WSsEQ5TdqYxoIrP1cnoteVF/O48Fp+C54+O+zS4UssL+bj7X2s/N8PO3cO87r3V3PhySN4vJ8hOA4JIsMio+pC4NPlmJ6Lb4Ungtk51gq0MUmA3e6+2KDmboUsocc2sq2ve1ZgfHX6+tqfn8MZweMxNNvneHfCncVpcPteM4Z53L5ME5aUJe9Zfmfalg0Tx+cMTUyfocf+D4DNl0AmH+XxZXgcWhefz4fl4uN7PZ3Rpct6e3tf6nXur+7q7e19EX5GHELYKYS78wQM0xxDrNIkjSnhFKZgGegYzL0Ehgkuy9xWDZzQWAkZ3r0yWxxafsyfS5fQ5sJceZUQ5O4VTb7eNRozdcqVG5+TuHpaggwOj8enyfIlg5PrU4+37eDjiJ8t0rdM06INkH+q2FG2MngxzPPe4qDwlnytQ44W1+tvbDab7/Z6"
    base64 .= "9ld/hRDGAMAdpiJcOf38sg8GWKHpi4ExXc21xvAKWvYaGmbOgYu4Tbwvs1WcxvuwHOTTKc1qwFqlY8jVRQWwFd8YXwa3X/LLeCUxLn4YU+XVd2/gW39foc/1MlqWG9tL3mP5daUmRc3k5Xo6JVW8tfStaexLfi1UdOTTpcPPRPEbAHDls88++89et/6mrmazeWKA8EOtGG0jbslwwxhiiAnLNFhfQAJsw/z7HqCvMjBuT/E+rILKi6nH1eNbp2sBmXz0HBU0/S4g9naZMisjICDKUw1PbPsY5TLhKf258HqZPm2Vh41Pqpj1dLU8GZ7Qe4vnKq+jMZMm8ttAkj9Tf6v0dCaFcfX5zFC4KYQwyuvS3+x13nnn9Q8hnAEA92hF8RIDkPxrDh/akZl8Q8hM/tTANLb21IkyuHQxXCa8qvd6OTUByKRJcUp8FIRWil8XkgQkb12BWvT0SX213Oo9Ffx07JpXFltuVUZSv2jQ1eMyBkGVUPJERTH5E6NiemlfRsv3SF/6XqVN8/kOgWjKGMHqOcFLcuqXvWttYcqi46h5UozzQKX0pAsAWwHg+hDCYV5//q6uZrP5Tvw/yACwJWFAWdISohgAMgIJM7WBPJM9OAFh4aqnwzBriesNnpYb7zYuPqfp1XtJhDVxmet1s+Uk71HhFM9zwGnrEhW8whl7RYtT8ggN1iALHkerrXPsmat6Jz21qUNSR6GhUjCNy/DZvtt0Jg2dzBPrV9HEtFscFlcLSPkR8WT542k1dxnussGQ7/WNzGPYPWVZTg8hJLP72f/u+3u68H8IQwgfDSF8vSzLRxPOZC4cOshZZ7TpiCBGcniMM5eGU5x7jwBV3lZpsfHiXWmROx6cagpM8nFYPbwvAJs/1kfpS/ng89qLi03x5crAemj9KI6e07DnA7F96ObilDZ8l3LwmfnKbdGq3Fhf0zaeB5jXQoyTPEgU1t3KScRVBcQ8MZ0tx7Y/KnVS57QN/AUATwPA6rIs"
    base64 .= "Z/1dufnP9cpZtt7e3teEEI4sy3IiAHwJynItAKwvy/K3ZVk+3Sybf4yWl/8gvtlsNvGXvYWSAtQKk6el6eWvpGUnFfX6JBhlWfZiL4EWmoSwCsdeCdMjTkRNVj4RKHMXSx8tfMRR9QKIBInFNBpPdAuNevR6pNX1UFJZwiNlMB70mkyPJLiYB5hPw1WZo5dF1dJ4Gm5pnJZp+BF7Tq6j1CHykGnVNqB/o4346e+4Y5sQ/Yi/yXdSfmoXbUvhs9QjqYP0plXdo3JHflM+jUvxSFuKrETqhLBK+SM+wkllpLhiu2r5wjfE1YPIqa2a5Y4SymcA4EEAwOORrwuhbA8hHN3b2/s6L///7y79F6KcMdALDzbA/zMLIQzAI8objcYYXFnAk05DCCMbjQbeR4UQcO/BqEajcWhvb++hmg6fQ8Bnfjfxh/X09LwJ75wmjO3p6Tk8hJ7DJXys4BgVGg3CL7goH0Ev3Q/v7e19E+bXMnD8hoDpDS1I60ihE+OoDEkvdBJ9GI8wpre3gXnHCg4MUxyjGlzeYQ2EBsHY3kaD6iHAtCOfGg2iHWnGsk3dRuMdeSJhRLc8Y10RD70TbUwPgfCL+Ie0CI1aV8VLdeFwwRsoDOOUxrE9AfkeqEzhA/OH+aj1oDy27RAwHR5SE0I4HNMLLxgC1QfxMv2NBsqHygrSRTKjbSt43hJCeLO0D+IgfiouBG1XAeQplo1xI3fv3j2iwfjbUF5Rbv8m1u3/Epc1AB582n9c/7j+Hq6/Rvn+H9kAinqlLmzbAAAAAElFTkSuQmCC"
    path := A_Temp . "\SSOK-business-browser-v2.ico"
    size := 0
    if !DllCall("Crypt32\CryptStringToBinary", "Str", base64, "UInt", 0, "UInt", 1, "Ptr", 0, "UInt*", size, "Ptr", 0, "Ptr", 0)
        return A_ScriptDir . "\ssok.ico"
    VarSetCapacity(bytes, size, 0)
    if !DllCall("Crypt32\CryptStringToBinary", "Str", base64, "UInt", 0, "UInt", 1, "Ptr", &bytes, "UInt*", size, "Ptr", 0, "Ptr", 0)
        return A_ScriptDir . "\ssok.ico"
    file := FileOpen(path, "w")
    if !IsObject(file)
        return A_ScriptDir . "\ssok.ico"
    file.RawWrite(bytes, size)
    file.Close()
    return path
}
SSOK_EnsureMainIcon()
{
    ; Embedded PNG-backed square Windows icon, no external image required.
    base64 := "AAABAAcAEBAAAAEAIADaAgAAdgAAABgYAAABACAAEAUAAFADAAAgIAAAAQAgAKMHAABgCAAAMDAAAAEAIACzDQAAAxAAAEBAAAABACAAJRQAALYdAACAgAAAAQAgABs9AADbMQAAAAAAAAEAIACLxAAA9m4AAIlQTkcNChoKAAAADUlIRFIAAAAQAAAAEAgGAAAAH/P/YQAAAAFzUkdCAK7OHOkAAAAEZ0FNQQAAsY8L/GEFAAAACXBIWXMAAA7DAAAOwwHHb6hkAAACb0lEQVQ4T82TW0jTYRjG/10VBt1UNwWRQQneVEZQ0kmNvOlwYRJZbssSjRDNTDswnLqcJ0w6OHXdiFiCEIpzI92MxLZspiWhTF1jlDotlzvYtO19n9hE4r/Lrnrgge/A7wfvB58g/HfZFHf/VKKkMSvh8pPrielPs9ca3kubsqPi5MmRzFqiClSdOqvDDdcSsMwAAfjhA4IAPAHA6QVG7W5cuduuFQRhg4g+l62RL2M1zEyDow5q149QaN3SYaER6ywFmOk3AIcXOJRSd1MkUDYYBkLwoj8Yho6mPuR1O3N43OYkYfNVvpjbHD6f8wXJDyC3QtslEqg0fWYGEGSmfFUHxSYp+XRGA6/fcYPOZmpo+8F7XFDZSX5m8gC4VaPXiwTKRqMpNPPcop9kt1upRmMkeZ2OhI0SftzST4UVHSQtbCWnZ4XcAPKr9d0iQZl6VTA8MU/xKbUUe1LJMUllvP9MFe1OKKW9yeWULKvnsWlvWJBX3S0WlKqNpiUAK8ykVBsoel8R7zquCDf6WDHHxMu5Z/ALuYhpnoG8qghBidpoDs024w2SZeI7GcxTZLDYyfzZQbXNb0gQznPTy2FaICYnATmVOp1IUPTI8M4FwL4YJNtCgCyTHvpo99HYtyUyDM1SYdUrGrL9JKsrSOO/gIzSbvEjnpA9qx9xAzYfU++nBbpQ9Jpkin7KKjeRVDFAmZUf6P10gExOpn4ncCRNrRIJ"
    base64 .= "BCF+27UHPVOhy7fzgNYK9EwB+glANwnobEDfDND7FZAUa0cFYc+WCEE4Ww9f0ijSFdoX0lJdm6RE2yYp/ts0edfzA6n1d0JfJhL85/wBuafOtUWSN28AAAAASUVORK5CYIKJUE5HDQoaCgAAAA1JSERSAAAAGAAAABgIBgAAAOB3PfgAAAABc1JHQgCuzhzpAAAABGdBTUEAALGPC/xhBQAAAAlwSFlzAAAOwwAADsMBx2+oZAAABKVJREFUSEvtlHlMVFcUxi+NVm1S25gYoxQtNqa2sanVSNKiYoxVukRR3FBErUZ2iFVTo4koqImaYK2g1gEXinUro2jVpIPFlc0NtIxGZAoz4CwMM8MMwzDz3ndO8x62sROsSf9r0i/58u55ufl959y8d4X4X/9eUWPFkNSFIix1qQhNThBhyQl/e6rrtAQRlrFUDE2LE2LquGDCCzQodEpc/kXNqRquuG/hmnobV9dbufo3K1f9ZRtXPrDyzQc21VdrLZx/vIbHzfr2khDDhwYTn9fA2JRD+i6ZVRERXmY/EQJEUPY/dTNPXJBXK4R4LRis6q2I9VmNtoAKdvskuH0yuiXgocGKXXsuoNFkV2t9owU791zEY2M7Ov1Au1eC1SOpQbpaB/d7OzU9mK0oZPGa4jqlE5dPhuIOn6x2uXqbFkJ8RkdLqtT6m52lECKaCk5XqrXdK8PWKcHSCdgl5sj4/bpguKL+mdvOtCgB7V4Zjq4eeLPFhdAJG0n0jaf3pm2jc5cfYNTUHIg+i2jClzuoyexENxEsHgmtbhkuZp63uvhuMFzRgIytZ0zKYbZ5ZQRkQmnZffQPTSYxaCXNzzhM/d79msSgFRj4wTqavmw/RL8l1GdYIl24qodXJrS4ZTjAHJtZfCcYrmhAWo7WJDGzrVNGAITrd5swNz4P5dUN6jSLMo9ChCzA7kPlan3gRAVmzMtFbYMVzgBg7JBgl5WAot4DUrO1Jr8yQRfQ5vEjI6cEsYka"
    base64 .= "xKYcQvTSfXh9zFoSby6n8ElZ9OmSPMxcpUF03F6s23kedp8SIMMmMcdm/EOAj5ntPoLR7sXoaTk0PGIDjZiYRSMmZdGY6O300cxdGD1tK0ZM2oTwqM0U+uE6mrF8P7V3A00uGVaJeU7G0d4DUrK1pi5mbnVLcPgJBosbCWt+QMzKg4hJKqCYxALMStSonc9OLsTcFQfw/clKeEHq8RicMswB5jnpLwhI3qI1dTKzqUOCI0CoeWTBq6MySYSlUkh4OoWM7PErI9NJDEsi0XcxTY77jrxEKvyJQ3p5QAczN7sktaNWj4xHrR7om514aHJB/8xWh0edQogYmrIoDy4iFd7QLqHVzzwr7UjvAUnZ2lblOzY4JPzu7HEHCEqHypWgPLueXRFHSm9jytTN2K65AqsfKlzfJqHew/x5SlGv/0GfmMziRmOA+Um71DOuDzhZbkJOYR0KzjVg9496nLrchC2aOpwoM2JvSQPuNXth6JBxxyzhmlFCTTtz1LLCimC4qtDIrOJfDMx32wj3rRLM3YQ9px9h8lc/I3VHJaYnXcKyTdewIf82xseVYsy8s7jR2InKp0CZQUKFmXC2XuLB49bnBrOfKeL9OWu1/nse5ptmQtVT4HilHdnHHuNwWQtySxpRdMWMzcWP1fe551tw+KYT5UbCdWW/gzk6+ZhTiHfCgsnP6YuZs1eXuH6q6+JfW5gr2phvuZirHcy3nMxVduYaJ/MNG3OFnfmqhVlnZC6qdvP0VcdahIiaGEzsRUPC3xi7cWvEwn0XIhM0uk/iD+o+XvynDzy3PqiLjNfoxs/PL+0/eu16IcTgYNJ/X38AxCLsR15jwfQAAAAASUVORK5CYIKJUE5HDQoaCgAAAA1JSERSAAAAIAAAACAIBgAAAHN6evQAAAABc1JHQgCuzhzpAAAABGdBTUEAALGPC/xhBQAAAAlwSFlzAAAOwwAADsMBx2+oZAAABzhJREFUWEftVWlUlNcZvhoblaZF"
    base64 .= "JSJmMRHDsVjj0YhWY5smxkRPeiQEjQGlJgpqg3E5YnCJ2rTBpS5xDWqzNIrxGG1Kc0pBMIoaoBUyWKIFwyYwwDD7wgyz3O95b8+9I4lO6nL6qz98znnO/eadb+7zfO/7fHcYu4u7uC0efIix+CmMJc5gLH4mYy/OuDXlfd1MeJ6xEUNCd7xDPB5938hVx5KWH3Fv+6hE/PFEpTh4Qvcdjwd54Lp1/6c6kX1cslJx84elInHJ4a5ewzOPMxYXHapwC/wy7qmk98yXGx1CgoLA/0CSvy+5ZBaxU3cYGZs8KlTpvyC8/xPTt7a6fEoYHr8Gt0+DW65+Dfw6ge7v5NpdcwcIti5N0eLRYPZoABGq23xi8ITf1jLGwkIVb8Sg+b8rKm9X4k4vh8unweXV1OrjQKvRgR3ZhTiRXwlvQINH0s/x8WcXsOuD02i3dKLTD9i6uDJgcmswdHJlbtvRfwnW+5XXQyWvxz1PvLT9ipeEkJs4vBqc1ygNyE027jsJxhJw38gMeP0BVatp6ACLmA/GZlFuUZWqWZUBDpObKwMWP6Ha4BcD4tZ9ESp6Hfo+kLz8UJecm2yhXdKrKSM+Ldjip5N3E+ufSmHDllGprlHVjvy1HGxAKmT97T0Fqub0E8weDqNbQ3snh8ENmHxCjHt5TwNjrFeo8jUMHDY385OATI7Vo8Hq4aqVXTwovuujYrDBrxOLXEQsYgGFj8qkd/YWYNgz7yhxNmgR3Tt0Ce07fA5eDjh8QEcnR5tLUoPJL8TPU97TyycNVb6GyOiUlUcCmhBChkfO0M2BdrMLv5i1k1j4fGJ959K017Ip7sVtxCLSiEWkgoXPo3EJ2zBi6iZiYa8S+/Fr9LOXtsPo8MLshTLQ6tJg9Akxafa+ltsa4EIIGZ6gAYLe5ML9Y1dTv5hltH57nuqG3mBH5Kg3Vesnxm9VSbc6u5CYdpB6RabR2Pg/kN0TgNED6J0cLU4NhjsxMGdlTsAvhJCzkwGSGfAE"
    base64 .= "gLP/rENRSQ0Mlk40tVpRVHIF98QsU114cua7aGixoKbJrPjhsVKcKqtVv5Xzb3FyNDs1tHuFmJS8VxroE6p8DZHRKRk5fq8QQibX5NHg1QgJi95H2JDFFDYig3pELyU2dCmxRxcTezid2JB0fLsOWUzskTeoT+wK6nl/Gi3bmAsfEZodHFcdGtq67sDA7IycgHwNDK6gAZmBSS/vRN8h6TQwbg1Fxq2lQePWUtT4t+ihiesUH5zwFkWNX4Oo8bK+liLGrKLeUQtp1fY8eEC4aue4atfQ2iXEk8l7bjOCFTl+jxCi3cUhKcMow1R8oR5bswuxeX8RNh84pbhpfxE27i9CVvZ13JOPQ7nl+KbFBqMbqv2NdkkNemkgSRm4eQeSM44E3EII+dq0OYMmZMDiF30A1iNJnQGsfxqxfqnE+s0PMnwesX7ziA3+DbGBC6jP8OWo0dthDQSfvsHG0WDX0OK5AwNJK3ICLiFEi4Or9LY6NXRqhNXv5mP4hHX0kylZFPvcRox4XnKT4sipmxA7JQs/kKGUORi6hEoutcHsJyVeb+Wot91g4OYjkAbkf2CTnavwyBZKI1Y/qVNNjiRIKJo8gIMTms1uDBidqQ6jntFLqKy6AwYvod7G8Y2Fo86modkjxMRZu2/VgYHDkjM+CdhJiGBwOKSRJmnEocHURUqse7X4CEYPwU0EYydHzOTfg/0wBTKQ/27rRLOLUGvlijUWDV/bhBg3Uxm4WQfChyYuPRwwQ4jGa61T87MFT7Imqx9ffm2Gxc1R1ejE5RaXOm7PVRph9wHlNR3ILbyEz0uaoHcDtZbg01/s4Cht1VBuFmLsTDWC3qHK3fjRmMRd5iqbEDVmTRmok7RpMHqBhBVnMPvNYnycV4/HZ/wFf/pbHdYfuIi5GaexYmc5MvdWYuGWChw90wqDF7hk4ihr5Shu4jivB4pbhHjkmayqUNEb0GfoG58fveAQFWZCeRvHZZNsoYYWl4a12To8m5aP"
    base64 .= "rYcvY87qYsxecxbPLiyArtaGaemFGP/rPERNPoqKJje+MgJnrnKcbgzyKwshu8ggekSm7Q3VDMFTE5+ef0hcdApxTh/cpEyvodIQQOaBKiRknsWeP9cidcN5rD1YhX25dfjVgpPYcaIOm4/VYuX71Vh+sBol7cCpBo6iBo6zekKpSYjRiXsDjI2OCVX8Pu59ZcOcDadEhVWIcjPhdJMk8GUbobSdcNFKKGsn6MwEnYVwvpVQ1kE430YoMQTvL2wAvmgi/MNMKG4TYlr6CcHY9NRQqZuj56zMCUkHfbv/3izyrnBR1ChEYaMQJxuFKGgQ4mRDcC2oD17n13+fn132iaxPa8VPX9hpYWx6SqjEHWBMLBuwYEvUxLfPxDy3RffYt9yqi56yRffYlM26aEV5HfysGLyvIiJufQELe3U1Yw8/ELrzXfzf4D88IOigDyYk9gAAAABJRU5ErkJggolQTkcNChoKAAAADUlIRFIAAAAwAAAAMAgGAAAAVwL5hwAAAAFzUkdCAK7OHOkAAAAEZ0FNQQAAsY8L/GEFAAAACXBIWXMAAA7DAAAOwwHHb6hkAAANSElEQVRoQ+1YaXRV1dneQQ2FoMzIIAkEWCC2UvHrZxXKoPB1MQgB0UoYbOYQEgJYoZRBSlAqHw6lWAELbZMqFIiAViHMYQwkQAJIGDMPN7mZ7pQ7nPO8p+vd555wcysUaPuja/Gu9az3nL3vPed53mHvfa8QD+yBPbAH9l9oM4KFmPq/QkwZLsQrI5qDx/zHfe99543rqcOFmPZjIab39n/Tv8+CXn9cBEYsFT2Sznf80RLnU+PWaM9O+q327KSP/gGDfWDc82cHh32kDQ77UBvM14zJBtZqA8e9r3V8bplL9Ei8KIKiV4jOCV39Kdy/fW/6NBE6zzTjrR1axvEbmqnGprkVVVOJyB+KL0Dk8YHbC5dK5FSJGhkKkUMhsjhVrbjKpu0+ck0Lm71FEz2Tq0T76Kn+VO7dAqcv"
    base64 .= "CB35npaZU6QRERggglsFXCp0rzSHU1HhlP4WGj2Awwu7B7C5AasXFpcOm6I/m9/x2TeXtEcHLddEu6hEf0p3by3CfxY64jdaUWWDJN/oUeFwK3C42eto/A74zjPsXthcOqxOFRanioZGFfWNKuoaVdQ6VNQ4VJjtCswOVYrIOFOitXpysSY6xIzyp3YXNqXzI73n1J24UC7J6y9Xmkgw7C6liRxH3siQIdaXeKPfvMWlosHZXIDZoaDarqDKrsBk4wIkvJeWrYlOcTdFyNvf82d4Z3vo9ZXRb38lyVu9UdO9ol87DREqnB6OvIJtX5/FBx/vQcaxy3ArKhweXTSLaXQp2PbNOXzw+wzsPZYvx1iELkBBrUOPfLVdlQIqbQqqG4E6l0oDJ/xOE61nvOFP8Q72amCL4NmFJy+Ua1yTnG6LU/F6HVKMV4Cs2V1nIFqGQwTNJNE5CqdzC+U4C2D/+ZfZPvPRlJVbKOu9uQA9Aya7ggqbgnKrAg8R3tmcxb2Q4c/yDjbhmb6j3tEsLlWzeSBT3eBUvF4Hk5cZcOsCEpdvg3js5yR6JZLoEU+5l0vluDH/q//fDfHoTIjeiSS6xNLRM9flePMS4gzo5WMIqFcJh/IqtYA+yVVCvNrGn+ltbPLPRkf8QUa/XtapIl8k4SOAyXmg1/bA0StJdI0n0XuOJPje+gPNan7467+F6BwDOd8hitZsOiTH+VksQDawg8tHleVTYdUFVDsJ+ZUOreNzS1UhpvT1Z3obmxI9cXaaFGBEhz2nmkXoAvT0Mol1qZkQHWNIhCZTQOhcEr2SSHSdRUvf/woej4KtX+VAdI2T5ANCk0n0nE1BfZOx7/gV+f1GkFcANzALUCX5MquCSgfhZq1bCx6xUhPitUH+TG9jYTETE9J4o/Iub4pErTcLXE4szu7yYM2G/WjRczaJkCQ9+p1iSQQnkujFkY6m/i+loGX/uZBjTyTI7AT0TSbRfRY9HJxAi1fvRmm1BY0q"
    base64 .= "NSsfJl9qUVBhJ9yocWs9h6doQky6WwGToickpGoKGZHRU8wiOAu8eWXlFqHf80tItIskEcJ1PwtMbm5KOjoNXkSiSxyJPskkusVDhMwGl03wkCUYH7Ueom2kzJYISZR902XQL3Auvxx2BbJ8ZPQtuoByO3wE3HUGJkVPmJWqcYkYSxt7o5Q47as3HoQQr+pRbRtBj/ZLpj9sPSHn9mReRp/nFpMITkBA7yS0CEnA4NErkZdfJucnx24k8VgEicfj+DMkWk+nb45fhZuoqXmZfIlFQZmNcM3MAlZoQrzytD/T25gugB/I5A0BnAUuIz4OVJht+MmUD/H4wPmIejMN14vNkhyXHfuw+E8hCYYkUmCPOGQcz5fjnFX2aTvP4OmXUtCqewwif/m5PG5UO/TaZ/LFDTpKbcBVFjCMBdxDCb08K1VzEsmm4o3FV4RD9e62bhWVZkvTSmN1euQ5qLregY4/XCjrPCA0iUTbN/Cb9fvgdiuotrpQwwchfna9A9kXitHgcMsFoaYRTaXD5IukAPIK+PW9ZcAQYLKrsrFYCAvgg9i1khqMDl+LgS+m4AdjVoEbtd/IFeg3Uvd9hi/Hw33nUEDvJAoITURASCJ1+OEC9Bq6FMFDlqHnC0vxxPNLEDJ0GfqOTEGPwQspLH4jsTiTQ5Wlw+QL6hWUWIGr1fcpoJFILmncWCyCs8CRXrB6N0SL1yC6zSId8V743Pdi8kkkQhN584LslW6xkHPdZ91CD+/nH5uJjKwbsIJk9AvrdQHFFuDK/QpwcFNZVVRadQEMTv2q9fshHplKokMkRMcoBomO0SQ6GYiRx4Vb91E6OkdCdIqCPmd8L5LEo2/QY0/Np0uFNTC7CEVe8jfrFBQZAn6y/F56YHLU+PhbAnhXNLJQ06jCZHEj7cuz+OzLHOzYl4fte85j+95c7MjIRTpjXx6+2JcnPWNHho7tjL25TUjffwE7Mi5g07YsZH1bgToXocSIfp0uoNAC5Fex"
    base64 .= "gHvMwPj4P2t2IpRb9ZWBRRgwO/Tjw9n8ckxP2Iyw2I0Ii/sUE+M+xYTYjfRyzAYaH70B46J0jGVErte9d2xc5HpMid6Ar4/qu3GDopPn2i+sVyX5G14Bl6UAzsBdCwiLGT8rVbMRoUwKUOXqYAjhxrYrhKfHrIIInE6icyyJznEkusR7vYFYHXI+hkQXLi2G9771dHR/bhGqbB6Y7LgV/Xqd/PU6BQX3K2BcfKpmIUKpRZXLGsMQUWkDrAph0NhVJB6aSqJ9lA8idfAO3cxHyA2PmzmgD5+Z5sgm7vH8EiqudcozD0efI29E/3qtLuDbKpfWc+g99cCkaBbQQHpaeVVgz8ubIaTOBRzKKUbSkm1IWL4DSSvSMSclHcnvfCEx992dEvMYq3T/y9W70HfEr8ErjxTQbRb1GracSuvdqLCRjL5B/lqtjpsNhoC370MAeEVQ5apgiDCywdd1HpIbEO+uvAPzCsWewWMMY974sT4xdqM8F+kC4qnPiBSU8nOtaEb+ao2OggaSAp4YskwT4uW7LSEWkKbVgaOiysgYInxR0sDlpfeHsVqx1xvf2ztez+O8MY4MXwteNuUBsEMk9XsxBSZZPuo/kJfXdcCpUpfW/QXOwF0L4B5I02pBcjmT8DYXi5GCpAi9P3iz43OMSW56fM3nGuh7iE1FlQMSfGR+/4+ZaBs6Gw/1SkBQcDzeev9r1CjURP4KE/cKyDUpyDYBmUVur4Bxd1tCk6NGRf5Rq1Z0AfzwG7W6N5rMEFPrItS5CZUWD+wqwcU/gpz6oY//59HvIY8hnAEHCNcrLci7XoVLxXXytHmzXifM5NlfNis4Xa7gaKmCUxXAoQKX1k0KmPgDf6a3sSkTnhz3oXbOTHSlRl+TeUXgCLFnsCBTI3D821qMjt+HIa/uxCfpV7E3qwLDZv4NQ8J3I/N8FTJOV2DQxHR8f/x27DhUjF1HS7Hw43PILbJjWMw+nC2yodiKpuifMyk4WqLgSLGC"
    base64 .= "zBIFJysJX12yam2eXuASYnywP9Pvtpbhoa0GzFN35dZrp02Ec5V6Wpm4rE+vCN4n5n10Fg8/uREfpF3EpYIGvBi7FwN+uhWbdl7FhYIGdBu1BZt2XcPnewrQ8/+2YsWnuegzZjueeiWd1mzJlwsBPyuvSsGJUgWHihQclvBIn11D+HhPoSa6xRUI8ewj/lRvb21mZM1fd1K7aCMcKlRwrETB+UoF+WZvg9UoKLEBZwutWLwuB98f+1ckrzmNc9dqMeedk+g3ZhsW/f4cuoz8XB7Ha51A15e2YMHvziLomT+hzY//jEvljSiwk3z2wUId/C6JAh0XrIQpi77WRKvwzf4U72xB06Z2feFd7WCBkziNHBl+wdFiBdnlCi5UKah0cwayMTkpA89M/gJjkvYjbuUxivjVYTw+NBWLN5xH2PwDGPL6TgwN341Jbx7Eu3+6iKExexGzOgedX9yKPVcdyCxVcbBAwQEDNxXsv6ngVBXhr2frKOjJBZpoNeN//Cn+c2sz4/DYpHQt10I4Wgoc9kbHeNGJMhUZ+XbMXZeHtz65gIsmNw5eqkfymjNYveWq3EXzKl2YuzYXc9bmIbvCg/SceqzdU47j5YQFm67gL1kNOFysYt9NBRkGbig4Uko4VkkY/NomTbQOX+9P7e6sR/QTon1U+fRle7WcOpINxcQ5Oox9NxQcLAJOmwlnaghHilUcKyOcryecrSVZw0eKgexawhkzYX+BisxSwvEKkiRPmAgHCoFvrivY0wQPTlQRDpeqGBm9RRNtZp689/9Ffa1rxEDRPvLGyKjPtB3na7WcekJWNeFoOSGzTAdH67vAZI3rwyWEQz44WOyDEsLhMsJJM+GUmfDJ/mJt4Nh1TP6ACHmjnT+le7dusZ1E0MzUoIELtbD5O7VV2y5rm4+atM9O10r8JUtHWladlsb+FF97vQ9S74BPDpRpizaf04ZFpGkieI5FtJ6xTGgiwJ/Kv2atpv1ItJz2gegUdSag"
    base64 .= "d1JZywHzqwMHzDMH9p9nbjngTXOggf76WGD/uT7XPM7gsfnVzcfnVYuQ2QWiXcQBETh1oWj/857+r/4P2PjWQgxv9+/BqLZCDAz0f8MDe2AP7J/b3wEcMYdKKehoJgAAAABJRU5ErkJggolQTkcNChoKAAAADUlIRFIAAABAAAAAQAgGAAAAqmlx3gAAAAFzUkdCAK7OHOkAAAAEZ0FNQQAAsY8L/GEFAAAACXBIWXMAAA7DAAAOwwHHb6hkAAATuklEQVR4Xu1ad3xVRdqeoKwi0lsKgQRYCwiK2FZZRdzifqsf1g8UkpBA+k0CohQLorAi7qcinUSU8qFsCKEIhiIJhA5CCCVAAqQnpOemJ+c8M/t7Z8659+aCLibufv/k/fH8Zs45c++d53nLzJzAWJu1WZu1WZu1WZu1WWttwPu9mfcbdzHvqUOZd+QwBeqb12bfvA7/mfvUN1unzw+Ydh/r/8Y97J633dirsbc4T+M/Z++/3455T3ue9bZ8xXoEnWe9QiuZe5jOPMKFQpgdfR375rNQp2vCDZ6Z8KTWouARDtYntJr1Cr3EXC3r2aDpr7ARQe2dp/jvM++pL7MewalswFtixEtLRNS8rWLlhiNiyw/nxI59aT+L7TdCktm/IL5LSrNhW9IFG7YmpYktEhdE7O5zYsm3R0T4h1vEsDGLBPOaJpib5RwbPPNV56n+uha0sj1zt8SwvlPFy2FrRPLxyxyc/v3/oaYJ2J50no8ct1ww96mCDXxjhYzOX92e/eI21idkV5cH5ogN208JcwINGlDfpEvUGa3Zl2jUJGqbQb8BNNQ06qhuUKgyYK3XUVmvoVK2OirqdJTX6Sir01Faq6GiHiAnNHKO2Yv3COY9SzCvqHgmhIszhdZZn6CNPUbMESfO5Uji9RpQ12gnqMj+a/yUADU3EqDeFEARdySvBNBRUquhuEZDeYNyyOINxznzmiWYd+QyZwott77hEbcMnC72HE3nMuxowg0E"
    base64 .= "NWnZSigijsQkcVs0OJM24PBdzQXQbixArWYjX1KjBCiq0VBSq0sRpn26izO3qYLdPe15Zyq/3Aa/6cq6Ta6a+VmCDHvHSSpoBuzXJjEpQJOalCPonhRAEjfQqMuochyncW4T4Prwt3ufcK1aobQesDYCw15YIphr6CU2+P3fOFP6ZdY7cL77yI9ERXU9GnQuw5I8Y+aorU/3HYQhQib5lAt5WLEmCctWJ+FoylWZs/SMiJuCUd1o1IAdSeeweFUiVsceRlZBOZrAZQ2osAmgOUSAjuIaHUU1uiRfWK2hoEqT9WD9znOcijUbFNWKlaHv1A6si3/ujE+/l94nb9ihKfIyTKm1Fy4SgDxMRA+fvIJbPUPAOvmCdfYD6+mPuO9Pqgouo0mlDF3P/nw7WIfxYF0mctbRj3s8Ogt5RZWgr2oWAQ4pQKFPIAEKDFyrBUrqgbv+ulAwt7DvnGndvHmEj3LxmiIOnMrkerNwVKSbC2IXgDxL+U6k5i3ZCdbRFy4DIsAGRHLWyY9/uGiHfGbWgXoNOl3/7qX/BeseAOZtAetv4cw9mJ88r4ou/a70/g1SgAQg7+dXacg3WoqCiI93CNZjcikbFNHZmdrNWY/JM9xGzhPF1gbUaBwVxnJkFiQzNwmmAGb4U0jTxMdGfAXWfTJ3IVKEbv58/ZZjtlpA0MDR2KTB+8nZYG7BNgFcvML5hcuFNgF+KgIcw1+KUKWhhnOs2XFGMHeLYAMjRzhTuznr6h/z8MuLRT3lYQMM4ppNAAlDFCWAymciReFfVVOH3iNmcuYRxl3I+4TeQfzPPkvlakIwhTqdlot2nqFgXhHcxTuCM+9IzrpP4kvWJcuxZvQpAcwIUPkvyZsRYKBM40g8nc9d7plJW+kXnandnHWeGPe0b7Ro4uR9+49Tq0Bi2AWQ+UwbIU2Rmrs4gbOuk4g4XAZEcZeBU7jLwCjOugfylwOjeYW11lbxXwqJAesxWT6XY0msvmG8671TkXIh"
    base64 .= "X46paoAtDUgAFf46rtXozQTIq9JQ3MBxPKMMHe6fLZh72ERnajdnnX03j/aLkQI4Kk8hSBNRAhgpYCyFJqEte1LR3jOcs34RBqkpnEkRomRLwgwa+R7iE1IwY8EWsJ6B0utE3BRAju0TzHsPe4vvSDxr+25HAYh8YbVuI55n1ZBrNQS4XIY7HnhPMPdwf2dqN2ed/eJH+64UVFDMrSeBco/EoHskAhVFyn+aXFZ+Od76Wzxc+oZy1jfc8PoU2afwZ16KmCTnGsJZn0Aw1yAw7wjIe/0sXIlhCEefdQvmzDWIjwuNwaFTmSCHlNYZAhjh70g+x6qhqN6MgHcFcw9tqQC+m0f7RosG4wflzsvIPVMMUwAdHOs2H0MnqvZdAiQRl4FENhKsRyB3e/QdvmDFHjCPUM48w+1hTvkuvR3JmVsIbz8oAkGzvgFzD+Wsf4QaR8JQYezqz1mvSdiw45QsnCSAY/7fSIA7ZAq0UoB6EoCI16iNhxLArAd27z/43Mdgd/rZJ01LWaeJuGvkbJ6alifHfPBFghSE9QsDieMyIBJsYARY70D8xjOUf7P1uBw3c8FWzjr7S1FcBk0xUiKSsw7jedicWDmGBLCRryLyOnKsOrIrNRTWcxyTArQqAvzin/ZZKeo4N3ZdtO46C6BqAE1o1t+3cdb+dc5cgznr4i+9HTR9PcqMYtdoFMfobw+iy11RaqmjiHEPwaP/NR/mmk8nTGrXbDrK3YdPB+0dZBr0DuSs5yS+92gGbwBX4W8jryGnUpPks0iAOo6j6aYArSiCJECtVPt6ASgFVB3Q5bm8pr4JQW9vwOAn3oVf1GocO50pidCSqM4FiljA9PVo7xYMF6PoMfdg/Hb0B7DWNMj8lvuJRjW2sKwG73yyFd6PzYTH/W9g6foD8vtoDiSAGfoU9kTeFKCgmQAtjgAlAG0qaLkxt512EewC0MHFrNL/Ck/+z0IuN0cU1lQDPMNw6yALcoustjFE0vFlC50J"
    base64 .= "ah0OS1VN3LbxMQUg4oTMCrsAHYa9I5h7cEsjwEcKUG0IQIoXGacuujajoBEcJ87lYvK0dXg1bJXc/b0StgovhcbgxeBovBAcgzFB0RJ03fPB6XChIjmAipwFLl4R/JaBkXzUuIV41m8p/ui7FH/wWYrR4xdj9PhFePr1RfijzxL8wWcJnnzlc/hErUZGXjmvaIAUwCx8JnlCfh3HkfRS3CEFaHkKbDIFUOutqrqmABQFVU2QYer2yEyw28fLzYwscrI1QdfmvQAwT7UzlOQJcpscwVkvGhMAynPZp+VQYrK6lgjirN1YPuGNtTLqTAEo9In41QoNV8o15NeSAGVKgD6tiIBRPitFFbjcbFDI2QVQqUA5u+dwOlhPOsTYly1F0AmU8yak92Ur9/6UCi7eFu7iHW70zXEmzPGRUpCHxixADTgKqnVZ/LIM8qYAeaYAQ2e1RgDfnxTATIdacJy6WADmFqSqdfdJ6kTXzZ+zbgGcdQ1QrQ2TjNYf8pnERLMF60bwh308jaPvcvi+dmN5yOxYKT7lv8375QqmAIfTS9Fh6NuCuQe1sAh28okf5RMtrIbSFG7OIlAU1GocX8WfwGshMRgXuRoBM9Yj+N0NCHl3A8Lei0X4nI2wfLARlg83IuLDOETO24SoeXEGNiFybhwi526S9yPmxskxEcZY+kz4nFgEvv0tfKatxYQpa/DeZzt4blkdimt1Gf427xvkL5dryK3lOHSpTAnQpzUCTFihBKjSkW9VApgiONYDx1WgtKoBlzKLcTGzGBcyi5F2tQhpV4pw/koRzl2+hrMZhTiTXojU9EKcvqSQcrEAKRcLkUJ9A+az8xnXYG1QKwC9lyCU1HHkOix7ZuibAuTUGALc1xoBOvtuoRSo1KnYKAHME5cpBMEUgUJyyboDuNMrHIzOAnS87RemQH3PMC7ve4RAIdhozX4wPePGfflCRN5zD0LPe6cgbvcZ1OsqHWkuMvcldGRW6DbyzQSQNaDl"
    base64 .= "AsgaUKFz5FXpyLNSGlCr1l4ZCQZK6oCS6iZ4PPa2Wgm8Iu3wjmp+bbtvwCvCgMVow+V7Afs9C1hHHzwzYQnoXELR6Fj5CSb5DEKZEuBgq1Ogs+/mpyasFOWaEoB+1CQv4fACorSeI6e0Dl2HvSn37zZyRF7CibCtf2MRnFcQWg5HvfYFaEkmJ9hy3wj7KxXXC/BrpIAUgN6uyINGpQo7yj2agBJEl0JQkazROSbN2gBZ1fsEqf27m2xBYUxbXtl6EGTIO0OFfb9Qeod4nQB/8lvKaVdKApjedwx7Ip5uIJsi4GIp7rhvZisE6OSz+akJK2wCyL12hQo9KYSjCFb1coJSYfeRy9ialIbtyRfx/YGLSDh4SWLnoXSFwxnYfTgDuw6nY9eRDDl+t2wzcPTUFVjmxMrNkG0fQBHSYzL/S8BK+a6P5uLofSJPpC/96gJ0JgFWilKNI7tS/SjBPHTkVKpQVFD9wmqA9g10gKJTJB2lqSXQPQKRMEEhTTDHU6VfuHqfejXuJMBzQV/KsfTbRN7R85dKFZwF6DCEBJjc0o2QX/xTPtGitIkblVYJ4CiCI+gs7hgRarVQr6zUiqGKKMGx77iy0HI6b/luJwEi5CboZcvXUoBmRc8gbApginCliiPhbClulwJMamkEUA2IFsVN9KNKABOmEI5QQthFuH7JNInTfUcB7KAqv3j9YbD24yCLqblE3jqWR360RUaN6X1n4oSLpRpSizSklHJsO11mREBLBehkF+Cqsc4S5JbT8AK1NlGaCdB8o+SMa9VOMO7R3/ayS2rlabLvQzPQc/ib6DP8LTz92iKculqG/BrgsoPXiTCBrtNKNJwo0HAoT8OPxUoAFQEtrgG+cY+NXSYK6pUAZs7RBCTMJUiKoksxzAJZpXO5MSLQzo3eKZJ3zbO+3DHW6rA2qj6NofuVjRwVxp+66ah9ubAaFY3qs/k1XIW8A3ECCUFeJ+LJuRoO5mo4XsQRf6oUtw2ZJZhr"
    base64 .= "sK8ztZuz7v7R3s8sECcKdVwqgyRKEzAnQS0JIVtDCEqFiiaO3aeK8dfQ3Xj8tW2Yv/osahuBQ+dK8d/hu/H4+G34ePVZ+Rq9pKoJUz45hkdf3YygDw4iq7hO/nXX8slRJBxTfxWa/sUpzP7yLPJrlBNMz5PXzxdrOJavYX+OhmQHHC/mWHsgj7sMpP8+EzzGmdrNmWvgmx0GzxRbTpfj2DWOlGt20rLaGpMwRaHJFdZypGZV4zdDV2GU/w5E/f0oRgYk4EJOFTo9vAaPT/gOb352HA+P34bS6kY8E7wT7e/7Ev6zD6Dj8K8w/NXNKKhoALs3GgvWnce7K1LA3Bbj28Qc+a7fFJwEOFmoiCdladiX3Rwnyznmb0il8Besf9QDztRuzvpFPM56BYq5a0/w1EqOfVkaDudqOFdsjwIZgkY+0j16GXksoxLsnmgMfi4Wy/+RhtzSOuSW1KHdkBjc9ZdYLNuQhsLyBpxMrwBzW4Q1CVekp+OSssE8liAuMRsDn4/DkDHxuOX+GL5uT5ZcTjMN75MjDuRqSMxS5JOymlSb2YSkTGo1nLZyjJ21RbCufkVs2LSOztRuzkasbM+6Tbzy6GsrRUoFR3KOrn4oW8PRPCWEY/U1RaCt857UEvjOSMSdw1fBc/Q3KKhoxIlLZQh4ex86P/Q1Bj23EV9uzQDzXoa9KUVSgP1nSsD6L8Oq7y7j7hc34/b7V8NlSDQSz5SiDFx6nMJ7b6aGRIMotTZcVe2BXEhR3H4/X7DegRucaf0y8wyZ4eI5VSzfeQWnKrgt3Eh9AkXE6Wsa0gwxqGB+m5iLZ/y24cCZIgR+dATMYzGWbLrIx1h2ITm1CNMWngDr/Tm++SELdz62Bk9N3I59Jwtlytzx4Cr8mFGJ2x5ejXdizuIJ/wR0fOBrfHfWikOFsJHfe1XhBwfsMe6lWDneXH6Is14hgg2MeNqZ0i8z+tt6r8l5dz/7mThcqONgPqlrhp6GvYRMDfuzVFRc"
    base64 .= "KAd2nynD/S9tQrshK9FpxNewfHocqZlWPDRuM9oNXo6Ow7/E+PeSUa1xrN15Fb0eWw02OBp9nliLdXuzkVGuo9fT6/G3f2Rgf3Yj3Ef+H54K3YsDeToSs3RF9oodux3aQ9c44s9a0XX4+7QD3OVMp2XmHfkc6xEsXpgaK1IqOZJzYQtBAglgm8xlDYcLuFyGtp2uwq60GqRbOTIqOTKsHIlpVuy/VI0r1Rxni3VkVHEcymlE/Ily7MtswqlSjr1Xm7ArvQG7MxqxPxfSs/GpNUjIaJIkdxEuG3C43p/HsS9PxwMvLhGsx6Rq9tspA5yptNz6hc1jvcOFz3vbxI/lHAfzaaIq5EzypmekR67q2JfDkZTDJQEZnpSfeVyC+ub4xGwgWd4DdmWo+0nZRFxXpK/q+CET2HlZQwIhw4DsN0kcKuL4IasJv3s9hv5XiGBeYS1c+n7OPEO/YL3CxJ+D1opdGbU4WcmRlM2bhaMpwE9BPW+6brzpUSLp2Cei36dr+N4gTa3Zp+dJuRzHKzi+Ss7F3X/6VLDuk8G8w193nvqvZ/0t01j3SZrbY3PF9OUHRcKlWpwo4zhexnG4yEAxlx6hfDxogPo3gvn8YCHHAQckEwqM1ql/sIjjSKn63DfHijFu1hbRftAMwXoGXmUDQ1tZ9G7GBoQ/RP9tlvUKFr0emSueDftGRC7cLz5cnyo+2ZQmFsSliY83nhcL4ghp4uO4C2JB3AUxf2OaxMcS58X8WHU9P/a88eyC+ChWPaP2I2M8ga5V/7x45+sfxcS5O8Uj46LFbffMEvT/GJl76Gds6MxuzlP995q35ffMNWQx6+afyrr5W1nvyXSCE80R6gCH+67BgrkG0TbV6DuMl9fBxjW1Zt/4XM9JjayrfyHrFrCXuYe9xbzC+jtP7T9v3pF9WH/LPaxv+FDmETpMIVK1ze4Rgu9v3reo6+vG3QA0pp/Fm939VifnKbRZm7VZm7VZm/0y+yfjVpeF9pAA"
    base64 .= "QgAAAABJRU5ErkJggolQTkcNChoKAAAADUlIRFIAAACAAAAAgAgGAAAAwz5hywAAAAFzUkdCAK7OHOkAAAAEZ0FNQQAAsY8L/GEFAAAACXBIWXMAAA7DAAAOwwHHb6hkAAA8sElEQVR4Xu19eZgVxbl39RhzPxNBkFW2mTmzgoJBxH2LxiXRq14TH7coq2yzzzDDsEZDXKJxQQRF3EVcEDUmihuIKKuyg7LDAMMwMzD7fs6vzve8b1V11+k53Js/Pkdzv6nneZ/uru6uc07/fvVuVV1HiPbSXtpLe2kv7aW9tJf20l7aS3tpL+2lvbSX9tJe2kt7aS/tpb20l/bSXtpLe2kv7aW9tJf20l7+n5cBE3uK5LwrY1Lys5yUgsedlLzXnKS8j53k3C+dpNzVTmL22pjkXBbadxKz1jqJOWuc5Jw1vKW6ZKrPXuckZtOxqqd7Xcmhc2udBHUuJil3nbqf7s1b7ai21zhJ2audRNrX1yflrHI/g8/ptune5Fz9Odnr+P7kXGpHn89d4yTnrXKS8lY6yXkrnJT8z5yUiYud1IJnYvpPyhep+TeI/lNj/Y/i/5+SUJgYkzIp30nJX+qkTKxyUgvDTv9pYdF/alikTA6LpIKwSJgYFoHcsEjIC4uEXLUfyFHiP+Z9n9A1fG+eda19H23NuROJfa91v9u29RkkiROV0HdPyPckaVJYpE4JOwOmhZ0B08POgKnhmNSCBielYJ2TXDBTJE062/+I/neWlJxfO8kTFzsp+Y3OmdPDIrkgLPqmh0X3MVJ0GwPRaxxEYhZOOSsfnQZPQufBBeg8uFB2GlwoO/OxXwrQ+ZxJ6HzOZNn5nEJ04uNCdY62XKevPWcSn1fXqGOWiHbUfacPmaLa+1UBi/oe6rucTp9F34e2Qybj9CF0vdrvRJ85ZLIS3p+CjoMn8+8RidkQfdIgeoyD6DleitjMsEgpCMecOT0c03+SdFInLxHJhdf5H9n/jpI8cZCTmv+B"
    base64 .= "k0o9YXJY9MsMi273wknKxsDf/RUjJ72OWS8vx4fLtmH99kPYXVSOQ0erUFxahcNHlfC+FrNPW7teXVfNYuqonUNHq6Teqvb0ebuOt3wPnavm44MllThYQlstVHe0GgdKqiTL0WoUqWPsN3LE3lZj9+EqbNtbhpWbD+Ldpdvx6AvLcVfuq0i99kGIQCZE97EQ8ZlhZ8DksDNgStjpP+mTk1Pzz/E/wn/bEpOSP8VJLWhi4HuND4seY5By5Uzc9+RH2LD9MIIhQEr5/0zwL0joX5CgJS2WNFvbJiNQ20Z40hCSaKCtPkf30Geb71ndGMKK9QeQ8ed30OPcAoiuoyECWWHnzGnhmP6FzTH9J03xP8t/rxI7oWdMcv4n9INEfHZYdBmFX/32ISx4/xvUNwXdBxEE0NQSQqMWe19J0Lc9sTS0BNHQHNJC+/qYzum6+uYQCx2b/RNJnU9qmzypaQqipimE6sYgg2lLlZZKkobWUtEQQnWzIgU9g4Nltbhv9sc47ewCiO5jIFLzw85Zfwo7qQUfin7jO/sf7U+/JGSfGZOSv5vBP2Os/GVqDv42fymagyEFOvWW/xHQEwPPgOp6D1xP6hloJZF19rnWgJvzdU1BC/QgA17HwCvQlQRRrQlQxRJJABts//Z4QxDHaVsfxLH6EOpCigg7io7hprEvKLOQkCXJT3JSCzaJQGY//yP+6Zak9LNjUiaWOf0nhUXXURhywyPYuqvEBT6iZ9LWB7ABV2199c0W6NzbPbFB93q4DboC+MQ9PxJ42le93WwN8J54gHskYGlQ+x4Jghr4EI5p0BX4at8ImQoyP399fjli4rMhYjPBJEiZuEvETuzpf9Q/vZKUHYhJzjvipBaERZeR+K9xz6O2oZnBV8BZwPt6rQHcFX+9Bprbce+LJIC/zf++p0cBP4IAkSrfVvs1lto3PT9C7WvwCXRbjtUH5XEG3xDBI0F5fZClolH5RIuX7cApqQVS9M2QpEmdlPwN"
    base64 .= "IjGjo/+R/3RKYkZHJzl3m9O/MCxOH4HbMl927bwCx+vVBhwPOL1tdd4G2iaG3ft9hLHuszVCa4msryMS2DbfVfs2AbT47L7X44NaIoFnla9Al1oY+PI6BXo5E0BLXRBl9cpU/nPlXpySOkmKuGzpnDUj7KTkved/7D+ZEpOUs4gSHKLbKPxu1LMIAazOWoHQFJTRADhRnQdm5HErsTVHi7/d/1lcDcDAe2q/FQF8Dp8iQCT40dQ+93zr2Aa/jEB3xRwrEixYspW1gEjMlc6ZM8Ixybm5/mf/o5eYxMwRTv8p7PAl/fp+VNY06p6vH65+wOpBew/bPsf1du/T+36gDElOCH4Uwtj3mTYjerufAPo7+H0AjwSkAZQWUDbf9vKNBtAE0L3dBd6ofCIAk8BPAEOCkKsJJs36FKLbOEmm1UktaBbJual+DH68kpzb1UnKKxeB7PDJ8ROwZnMRf2lbjXrq1POo7d6melx0iQDHR4ZW4Jv9CFMReU8r4H2Eay3qe0Y4g41BlwR+B7CyMdIMKPVvCKCBNxrAAr2UpFYLH4dYjjWoKOHC256WomcaawEnJecffhh+tOIkZs3m3t9lFKY88aEHvi9uji5+wFuf84hE+5Y374LuCxODkWGkXyO0BtgQwPMBbMJEI49HBBMBeE5ga++fwHd9AFcLRPR0TYCjtZbQcV0IJbVBNEiJldtL8PPkiVIEsiRlDU/qP/E3fizaviTkJDpJ2c2i97hw/BX3o6a+Bc0heA+IvWYDrNWDrHp/aBVJAD9IVu+38gWUTDIOpy3kg9i5AhdE3X6k6YkkFxHJ355ps75F3RMZChrwbQ1gCGBsv9YCrto3BKDe7oFfUquA9wgR4s8dNWMxKLoS/aeEneTc5X442rw4idmzHErxdhmOeW+u4gekgLUSJqwu9dYGm+roOruer4vUEsYW09YFSIeDlDWkz6T8wsZtRXhvyQYseHcNFn+0Hus27kN9YxOfpwSU7Rh69l0T"
    base64 .= "wfYrWjg3zfftO1iOJcu24vW/f4M3//Etlq78HkfKqvkcZfFqmQQ+E2A7guz8eRpAaQGy7f7eH2LVr8CPLlVBiU37K/CLAXkQgWzpJE8Mi6ScH3EUkcK+pOwy0S8j3OeS6aisa0JTiAhgg+nZShLlQVuEcPf9EplxUwTweqhR7wTEmo37MPS6ByD6jofoOgKiywiIriMheo1CyoWTsPCD9Xxdk0UCpcY9zUQEIPCpTcK/qqYBw7Jfxi8TMyC6jYTodq8UXUdLccYYdDkzGxnT30JtfTOagvAI0GARwOQBDAG02OGf3fOVvbcJEMKR2qA8UhOUR9zjEJPu7sK3ILqNBpldJzl3lh+WNisxiTl3Oikc88uCRz9Qvd8F2RNbTXp5c0MMU2eRwdYOltkw6l+p/iBCkDheWYueQwsgOg6DiEuDiE/XkgYRmyZF93shug7H1+t28fcjgBUBLCdTaxZql0hC140pfB3iZ7dB9B2n28uQIj5TSe+xks5NfGAxX0v30vezncCIHIALvlH/ng/gOX0hZfNrgwQ8jtR4oPNxbQjFNUHUQuKj1XsV2VPywzEpeUUiMeM//Ni0SXEScj4QSflhJ3Y8Vm8+wDbKgOmPkyMJYItNCk2MqP6AIoDqpUFX9dPwMdtEF/h0OPGZ0mHAMiAC6RAd/4iH5i5RWkD7Awo0z8doaAmFyJmk39DUHETsRVMget6riBSfBockkAEnQCTIkKLbaDn0xkcUqYLK51ERgdIALgF0yjci/tckcDWA9vr9BKBtsT4m8ElK6oGj9SGk/PYRiH7pkofXU3Iv8mPzwxdS/wmZ5TSZo/+1D6he1YIIMFWPsMMkJQZkc00EAWwfIUL9R/b+phY1mjjrxS8gOg3X4HBPZZCYBAawzsPx2HOftCKAMQO63VBjSyhE1xwprULHs/Ig+oyFY2kUat8JZHDbRICLbnk0ggD0fU0EwM6fBbxNAM8E2GaANIBy/GzAiQDFNSEc1se0pfGC"
    base64 .= "sTPfJ7PEZiAmObfQD88PX+KyLnMScynfL0cWLuQH4YVBvoERdz8yXPJI4h23JoCx0RFqOtSiVfW9hQshOo9QoAcyGTDq/fpYCpIuI/H6+2s1AZTvYLx44/wR+E2aABu3HwRpNRE7QWsAAp0IYLXZdbS8+q4nNQGUf+IRINIE2NlAZQa0CdCRgHL+fASwSVCj1D+Bf7gmhDop8co/N0P0pGHjQvID3vXD84OXmEBmlpOUHyaHa87rX1sEMCGQnRjxjYv7gDfEsE2FbQJMGEigKc+f7L8K+4b8518hetzrgqN6LKls6q2ZUsSlS9FrNNZt3KsIEPTmG1B7JpSkOmP/Fy/ZoM2KUv+KALo9NgFEqlH4zR2PuxqASKS0GjmA9liAnQ00YaCdB/DCPBJl7z2bbxPAkOBYs8Sa70vx89Rc0DxEJylnmxBhx4/RD1qc+IxnRGJ+WPQeg49X7uSwyQbfnxePEEMG7TBFaACLAK1CNA1Us7b/e4vK8B9JGWwLCRhWzQyStv/KeQMNSS94fx3fQ+Ggf8IJtxlUQtdMfuR9iNOGaZXPNl/5AEwE/TlnjJMJl08HaaIgVOJL+QEW6S0NYFS/yQG4TiD7AAS+8v7Z9iuwZQQBNCGIACV1EgcqWhB35UMQsVlEgHIxsLBtJ404CRkfivic8MlJGdi0q4TtUiugoxLA1OltFDNgIgG799s91QD1xPOfQ5w2nDNjxkNXmiBLZcsMWL0myD7nTZMlOn43JHBFg2+0yuAbHoboPpr9Ct228i3c9jOkiMugCEN+8PlWSfe4BIiIBqKpfxMFePG/C77lAHrgeyRgE1AdxOHaEMqbJS68fQ5ErzQyAaE2HxtwAhlraFZrx4F52FNchfqQbGX3zI8nNWgIYFSiqyGimAOVA9B2XztsJt1LgFGhnpf86/ul6DFWEcCYAALeFa0RErKl6HKvPO8/H5UV1Q0eCQj4liCL8SmWrd4FmrOonMksnrRpCKVIRlpA+Rii"
    base64 .= "x1ikXHG/rKlv4uhBOYJqlhATwHoGEVlAPRZgO38kKt73OYF+AtSEcKgmhEpI3DDhFYieY8OcEErMucCP0Q9ZHCchYytFAN3PnYSi8jrUBYkAUZwfHgI1oPsJEukreBGCGQMIunbaaADT+596ebkUnUaqns4gMWAKeJpKRWIRwSESnH6vHHzNg3LnvlJug6hE7RnwQ6EQhlDv58mZ2V5bRqOw0OeozxKkIU4bhtvTX+T7W2CyoEoTKA1ghYDWaKA7+GO0QEQEYNt/A34Ih6qDOFStCFAlJW7PW0hklU5KQVgkZ1/pB+kHLH+KcQIZ34u+aeGeF0zBoeMNqGnxCGCPfrHoWNgmiNEGSgOorR0F1PLAjGf7jb2mB71t1xH8MiFDij5p0mGgVMinNAGBlu2JpRFojp3oOkaePiAHr76zmtuyZcK0N6U4bQQD6wFN5CJNYto0msbyOU4bIUfnv+62oxJY+neZgSBNhNYEUAmgEiaA0gK2w8cqv4aA9+RgdQjVUuKugjdpAql0UvLDIjH7Gj9KP2C59SQnIWMnE+D8yTh4rJ4JoAA3eW8z+qV+tDlW2sAjg+0H8ARLK/sXmflT4B84fByJF0+H6DZG9WoGN7K3KiGwqC4DHhEIsCwpeo1jL/7GYU9j+64jkjTA2MIFEKePghOvNYYb8lmaxZgU18/Q1xARThshbxg2R9L7BfQ9aUq4MQWuGbB8ADMWwOrfS/269t8F3wXdJkBQESD/DUoJswY4qa0JEGMIcF4hDh5TGsBv6+y41+z7SWBCROUAKhPgB9/0rC/X7ETcBVNZRUf27ug93iaFqx0MaOTEdRopO5yVJ8+85gHOrXMW0b3G71fQlhNB9BJHq2vYHHQejl6D8/HK26vYJzBEMBGBCQVtDaBUv1b/BnwNvN37DQFoazTAnRMX8hgFa4Ck7LYcGv5TTIwxAUMLUHSsHtUt0gLaFq326mwC2M6h5weQCbDBN8AfLK5A3szFiKH8d/d7"
    base64 .= "NdgaeJsEel/EZUD0JvNgk8F2EHWvJQ1CbZ5xLwRpCk/tuyredfjiqC7DIoVyDr320qkNDg9F52G44MZHsODddahpbOHfQCQg4isTED0CoOSP3fPNPtn9g1UG/CCKqpQGcAnATmCbagDyAdKYAPRGS1F5dAKU02wW3wAImwPdG4xfoAhA3nOQh1cN+Ft2lmB07svodFae5HCPct+twIwUztP3GYeeQydL0WeCmx9odQ+pegY3Hcquc7tu7K9Eg99nvJJYutZ2CG3h662xglEQnYYh9dIZ+GDpNv49FUwCSwNYw7929s9V/VbvZwJoEhgC3JX/pqcB2pYAt54UE0jfoUzAZEsDGLC92a20PZFJUFrASwaZ0I8e1sdfbidHD6LDMLhA8sO1H7rdYwn8LCk6DJe3pb+I3fvLcNrAfCl6jtUEMOragEWxvdubW4GowKeh4FGIvagQr727Vo029tUk9Jsb9jcywT4Hk46TUZKGp51eo7B643400+glE0DN9bPH/j3nL6TBN16/R4AiAl8LRQF3EgHYCSQfIPNqP0o/YLn1JCeQvlP0nRDuef4UJkBVi1S9vC4y0WH2I4mgSEAPwzYB5Dk3hoDG5iD6XzmDe5B6mFplu2ApAHnwx2TryKafeo+8Zcx8N1P48jurlVffj8A0BKCEjnufVuOe+mdbrolB4P8yMB6rN+zj9mbOXgJx6gj+rNbg2wQwg0ZkMtKl6HA3Mma+o7SA9pFMCthOAEX0fhPyaZtfVBWU1POVqDDwTnYCSQMUhE9KyLrWj9IPWMgHMBqgEAfK61HVLCNmuXoE8FKfthYgX8B1BBtU8oQIQDN79h+uwP9JyeKxeDv96gGlYnAmQgJl+saRBy/Tp73JWTkSiulpO+3xDyE6jJCijzEfLkBG1etjI0QAchCHy25n5mDFut3cjplyljb9TSlOHSZF3zQv6ojYUpuaAIYEp90tx0xewPcbJ5kjAE0AO+Y3dv9gVVAerGZhDXCg"
    base64 .= "skUe0OATCYgAd+WTDzBaOsk/hgngKGBCuMfQSdivCcCAswYw892URJoCEw5aySAdBRAB6C3bqtpG9Dp/qlbf3siescnmYbPK7zRSdkrNxkuL1rhOo8nrm9TuY/OX4WdkRk4fyc6atvu695vhXur9lOMfA9HxHlxy8yMwCSOTg6CcPx0/PPdTOL3G0oggawzPhLhmhAaPaASRPk+K0+6RL7yjvp8xAeQA+rN+0UI/Vv1VQRD4SkK8rXSdQEOANjUBRgNMCPccqjRAZZMiQKR4RPD7AiY7SI6R8QFIC5ATSA8qZ+ZiKX5xd5RQTMfi3cZQLC9vHD4Xu/aX8T2UJY7I8dNkUf3q+Xe7S+StY+fjlMRMtuVem1ojxKcjJjZdnn31TMx95QsXbEpBk1Nq3imgkT+qX752txx89UyIDvdA9BpvEZSAV8IjiV1Hy34XTpbl1Q2ytgWR6t9M+ogCvKfuLQJUeiSokBJ3TNQmIDm/rX0AKwogDVBWj4omaaU2rZEuPeHB+AKeI2hpASsXQFqAZhVXVjdg4DUPQpx6t3K+SDX3ozl/I0Fh1pDrHsDijza4vd70Uu+1MPWamRnifeejDfjtHbNw6oA8ODx1TBOLc/5p/Bknx6Xh1nufRWWNGi+wXyQxs5JMmMrnm4J4+OlP0H3gRClOvVuKXt4MIkG9v8cYKbqOkiYKIM1H2pCej2f7Ke2rHT9fr49GgP1VJCFUgDSAIcDEtk8EsRPYR/kA+8rrcTwKAQwJFAGMHxApETkBHQoSCeiBHTpajevunKWWjek2Ej9PSMevb30cr7+3lns7XUOTMv3z/m0hn4IGgDoNzFO9Nc4O83jEUPsD5BimQZx8O6WEuW0eibQnp7ijleo7NupXumklkYIHFqPnryZCdLob4rS7ITrchU5JE/DKe2oiCucB3PhfJYAi1L8hgBXqRar+IPYTAbQoDWDlAdrWCSQCZDABegwt8BFA9Xp7oMMjgCdMAJ0ft02BPRfA"
    base64 .= "rOaxdtMB/POzzfhuz1G3x9PAiwHZDBm708fNBJJmNZeeAOpEIWHvCZ5PYYaPTXTBM4nSIE4fiTszX3IJYI/x2zOb7HkLRDK6vri8Fq+9sxpTHn4Xs15Yhl1F5Vxvp4NNp+DJH7bzdwL13xr8EGsBjwCjpJOcFz6pbTOBrAF2iD4TOBG0T5sA8xJDBAH0MWsEVoEWASwzYI8H0EOl+YUNQbgraLjAU68nWx+iLc3G8bZ0fUNQcs+kY9NDjx6rxemDCqToPV4N52oCmEyfmkiqJn5SOveeHPVWMzmk1AYv9RJFzFIwdB0tF2N/TyONZCpoXKAZygRoB5Anf1oEsGN+F3zX5lsEqGICSJcAXYkAE8MnJede5UfpByy3nhQTn7aLCNBz6CQmAGkAQwAzu9UjgLdVDqHPDzA9rCnEAJqHx+vzwAhY7ZOQj2AmdbR6FZwmeVpC9x0+WonOA2mFLu2smRSviQjMPEKKBDoPw50Z89HQ2IzyqgaUVTagtLIeRyvqUUJyvJ57upHD1n5xWQ0OldbIQ6XVZiEp7D9SieLSGiYBaTPbCTRDv17c7/P6mQAhBn6fSwDtA/Bw8OuKAEkTwycF2nQ4mDTAhJ2sAYYWYm9ZPY65BFDsdglgzXkzJGANoONhNx3cqGwqgfjk88tw9R2zcO6Nj/Kcv3NueAiDr38Qv7r+Ifzq+gdx9u8exNm/fQADr30AZ10zE2de8xecdc0DkrYDfnM/+v/mfgz4zUz015J4+XSclKDn9utowp3o6WoEPdEjLkP+8sw8GXvxVPS5cCp6nz+ZpRfLFJxx/hT0OHcSug8pQPch+eg2pICl6zn56Do4H10GF8jTfzURnc+eiE5n5+O0Qfmyy6AcnH/9g3jnky0yKKVUWsCbAhbhAKqkTwTwBnyzT8IawBCg7Z3AP8U48WnfKx+gEHtK63Gs0dIAUcT2B9gUuAkhRQAKkag3/3b4HIhf3MXz+HhmjpGeYy0ZA47Xzxhrbcep"
    base64 .= "gRgWPlbOI5+/1wr9vFDSSyy5GkCd6zcBohetWThWSW+ScaRBIPpOUC9l0D7LBB57oLmRfB1fY2QCJ4y4rssofkHlg2XfEQlcAkTafzXoY9S/DThLhRaXAMoExLS9DxB2nED6dyYMNAQweW0lIY5zI0mgmG+cQs8HUHP8H6c5fqfcab+IYQ3h2okWv0ReYw/7KnD5jSHP/rspZC8HoPwAlb/3tAInc/T3iRgJVERxHUid9TPfgQeXVGJJRRrqPM2gvvgPj7MPQ7/fTwDb8TM234C/t8JIiI+PQ+cB2ATk0SpsbUkAygOYRNAk1wS44PNrTYoEpPpp3zYJHgFUFFDdBPbqL7rlMZ6OrVKpigBuilXl2vXDNWSwSXEichg7bwPLCZuIFLA7ldy9Tl/D9RPonAu61442Jd7ne+MA7ufrVDYRoPdYdDtnIg6U1bHTbBPAOH8c60dR/YYAvF8ZxDFIyWMBXUeHFQHS25IANBqofYDzCrG7tB7lDdKd0mzETHQwYkhgMoNkBsgzpskklfXNSLhsGqtrDyACXAPrzvbxA2zEd86ewOklfayeyqDoz1LTvklLGALQ+wRuZGDV87mIUcRI4VfR9LwBbWb0Z6fz2EbHgbn4rqgClS0eASKcvyj23uv9WkgDcBTwOr0IK+kFnZMCmW0ZBXAmUIWBQzUBGhUBOL3pSnQCuFqA5wsE1Wyi2ibEXVhgESAasGbfOn8iMMwIojuQZPd8EwlY9UoDeEDHUR5/gtJEvreN/J/rmgb/NW4df64UvcfJHkPycLiigaMmdgBrvLF+zvP7CaDtvk2AfZUhRYC81yC6DJdOUm5bp4JNIohMQEEEAUxs62mBSALYEQFpAvIDKptUXH/x7x+D6DxS5dPdh2gcNdq3VLT7tq537IZ3FkCtkz0qGvBCQdOWtvOuH2D8EFts9a7JZPsXKqegzYL9Gdp8nHqPvHHMc5zLIH/IRAAK/Na931b5du/fWxkiE6CigC4jlQ+Q"
    base64 .= "mNGWUYCXCKJU8O7SBpQZE6AzXEYbGGkVFWgCGC1AGbt3P9tKjKap1vzyJb2cIbqP4kkZLDQOwDJKvatP2y60bx2r8+Y68r71Nebekeq1LyX03qAWWlfA1NE9I3kyh5Io99p1Zk0CXpdAX09rCtD3od9B7f3ij7L3ORPlpt1HURuUrqY8IQH8at+SPeQDeImg8I+gASgMnPC9IsBk1gBllgYg1U8JDs8M2MudqDwBvQ5lEkQ0QELOIPWMv3/xHf5r1DM4/6aHcf4tf8OFv38MF9/6OC7+w2O45NbHcdltT+Dy2x7HFbc/gV/f8SSuvHMWrvrjU/jN3bNx9d2zcc09s3HtsKdZrhs+B9eNmIPfjpiD342ci+tHPYPfjZyD60lG0bGpm4vrR87lc7Sv5Bm+j4TaoLa43eG63eHe/rXDZuOau5/ENfc8hWuHzcHVf5yFa0joO/1xNm4YOUdOeeTv2HGoUtZLz1m28/9k/xl83euNBthjQPcJEYDfC+iqNEDbh4Hxad+J3pQKnoRdR+tdDcCpzWpPXBJoc+AlilSEoDSBFxKa2bSUWiWhmNnU/TuIvcq4WVHcjBXQrCkG3zf4ExH3R+vxluzmbQjlkLgt12QC834MDZDxvegzPtxjSEEEAZgEemzb9gVck2CFip45UPlxM4m0ogGoaqSlV4CaZm/xJ0qlUrjYHPKExufNewNmGJhSwN6afy2obWhBTUMzahpaUN3QwhFHZV2z2ta38H6FluO1zThe08Rbt06LOSZR96p2qE0aODLjAQS8mgWsfg9n/vRvjeb5m95PAz3RvH4X/ONaKoIoD0ncTgToMoqjgDYPA504CgPH82CQIYAZ2HAJwBrA8wn84hJCk8FkCo02qNRr5n62ajfunPA8zvvPR3HO9Q/jV799EIOuewCDrvsLBl77F04FD7h6JgZc/Rf0/82fkUpy1UyZctWfZfKVf0bS5TOQSHLFfUi4bAbi/XLpDMRdOh1xl81A7CXT"
    base64 .= "0e+iqbSVcZfdp+pZZvB52tL1gctmIOGy6dxu8hUzMOCq+3DhTY8g5/53sftghevoqff/NPjsI2kCGPAp368HffZXBiWTIErP9xOAnMDbc+lllhE0QTUs4tPaVAP8zImboAeDCrGrtB6lRAAN+uFq5QPwsTXi5dcILhEsx1CNFag8AfX4FxatUY7VacNpCXXJfy3T415eE8BNCXPKdryX+qU3f3qNt1LDdEzpYZ3aZaHr3PvVvEJK5Zp6bsOIucc9pnSzSTvTNDLJy8mQ09phOLoPzMG6bQd5YEsN/OjXvnTnIPD9U73MSB+FeP8tAfQ+mQAeDDJ5gLi2jAIu/9PPnPi03S4BjioCqGlNanTLJYE13u1phUjwlWjnkIeNgzzNvKi0Bp3OytGvantxfatpYpwljPZmkO86Ex66sbkJ5+zY3WQH7XOU1jWZSdOOCSF17sCEhTSp5Bd34OYxz7Ht98b+VYcwXj9N7uSeb0b4oqj/VuC7BAihLCRxGw8GjZROYpungt/2hoPPIw3QgKP1ku2aAdojgF7YwCKA0gSqR5ieEaEJ6oKsQt9cskWFVupV7ajvBnDdCV4GjS6GEPbrYt5aAh7wlM3zCKByCDqnYCefFAn0iiQ6L3DGGPS9aBqOVDWpMRLLNJq3fCKyflE8fxd4LbsMAbQQATgKoDxAYl74pPg2dQLf1lPCxnMmcOdRPwGUFlBj3UYjWCSwwsQSHSYaEnBkUKfU/9+eX0rvBnjJnVZganHB/1cIYO6xpnOz2KBaWsIQI1o20CWL1g4mGdR7vOxxbj72l9a6GT/T+w0BjNp3s31qK/0E2KMBZwJYZqAsJOUdea9L9gESc9qYAJf/6WdGA1AYuKOkHiWaAOZlBkWG1uBzvZ4EEc03MIsleQTg17V9BLD3o78fGCkGLH99NLE0gZUpjNQQftHfTxOHCNBzaD72lda6GVL799sjfsbeGxJQps+o/Gjq34jrA5w+Mtz2PoB5L6DPhHD3"
    base64 .= "cwvxvSYAMds4OEyEKiIDba0HwOf8GkFvddRAJKCpVO8v36myajQw4/Yw+8Fr0LjOBppTx+6bvmroN3IJuUg17gfTBt7Y9mi9P7rQ3MM+5xdKWjiDEmTm97WK+42tP27ZfiKAT93bQpqAhH2AHBoL+LEIoMcCepxbiO9K6nGkThHAFvqhZp+BN8SIMBVq9Qu1/IkyD+QLlDWAJ4le9IfHpPj5Hcrbpjl9LBO0sFfO8/KVF68lwmu3PH8zeUSd8+o4mrAjBHuCCXv5PMHjXyICkavXeNnvoqny4PEGlNar6IgHfVoN+YZa2Xy3xx9riQq8EdYAuXowKDEnLNqWAG/Ty6HulDDSAEe0BjCgmwSHTQIWbQONmWDRwBuHUTmIaph4b0k1hue+itjzJ6HbOfnoObRQnjG0UPY6b7Lsdd4k9D6vAH3OL0SfCwrR98LJ6HfhZMRePAVxF0/V2ymIu2QK4i+ZisBl0xG4dBoCl07VMo2HoCmeZ7mcYvtpSLh0Km/VtVOQdMV0nv6l1g3UTp8mgjs/wJ5lfMZ4GbhshiyuavIIYHL+Zm6f3+nzgb3zWOQ2QsgHcPMAPwoBeFLoDtGbnMBJ+L6kwSWA3fspycEShQgRBLC0gZkkafwCGjenDFtxRSP2Ha1BUVktisrqcLC8DofK63D4WD2OHK/HkYoGV0oqG3G0KlJKqhpRWt2Esuom3lIdbVVdM8pqtOhrymqaUK4lGAxh3sKvKOmi1wym0M/r8V4YaAgwDom/vg9HqpvZOabfZdS/PeBjh3zGFLgE0LIrCgG0E2glgnLb2AmkTCATYBxnAlkD1MkIoN0Ml0WACJNgOYseCSxH0SIBRQnkTJFHXdEsUWkJvZNIYtfRa2o048bsH6d7G1UdtUGhGQntm3Nmn6/RW2qX/tyRspEvLlrFU8ZbzTHwqX/WCr3GcQbySHULr+nXCnw/8JbqN72eCRAFfJcANBZAPgBpgEBbRwG2CTi3gH2AYlq80AVd"
    base64 .= "zWilbQQBtA1UJAixOeCHo4VIoXqLEiaEaxaUaXBHFvXiSt6LKHrWMQ8wWQNO1lu45li1Ebk0i0pHe/fZE1hpgGfeG1/xlHEzlyByoolnBrQGkAOueVCv+wP+jQy+NbmDejtLNPCZACGXBIYQRjPQ1iVA5+GcCj6pbccCrNfDtQ9gE8DYOEUCL9cdqQn0sieub6AIYEhhk8CkmIu1iTA+gjfn0Nt609DMUuv6entfi52ptDOUph0zWkkZvbkLVrgE8CaiGPANATQ5eoyRg//zEdZaRGD6rcbr99v9CLVvwPaLMQn6mK493CLx+2zlA8T8OATQawSdN5l9ACKADbzRACcmgZr/HmEa9Jx4ox08Mli5g1b5A2uBRTez2Bpoo0Fc4HXI6ZHAp2l0W0QCyko+8zr5AEQAZf+9yaC2I6iEJqdcfOtjqAiS+tfz/F3VH2rl8dvqnQDe4SeAZRJItpaF8H2dxE2ZC1QUkEAmoE0Hg/QSMToK+K6kAYejEoC2PhKcgBARpsIiie0zRISOrA0MAbxMImfdooBtAPdA97SJfeyRS7VpCDDvjZUQne7RawkY9c/OnzILOnfAi1N3GSlpQkk1pEtqegZ+m+8C7wdbk8CIqfv+WBDrS4JYXRzEjnqJm4kA5AMk5LT1aKB5O1gRYPuRBhyqVQQglhvQ/WKbCDMKZpsMVacWQFAawmiESEfRBYtArQ2FIgmgU8sRKt/u7dFA9+ptkpi26B+73vrE/mMKPTPYeqfQm0OYQUvCyPH3LQLN/vGDbzSArfIjbX9rApBsLQ1i7REF/priILbXSdyctVATIOtH0ABxmgDnTcY2TQC2cZZ3a46N+AkRTSI1gyJBdALwOEKopJbF8gE8G97KJ7A0g7tv6q3rbSLQMb3zcOhYPb8WJjrepd4y8oHvrgvQk+YxjsQ/V+3B8RavU5ieb/L51OujqXoX9HK1Nb1+1WEFPAmRYHutxE0ZFAUM0/MB2jQKoAkh6Tt5StjQ"
    base64 .= "ydhaXI+DmgD+2DaCDL741yYF1UeQgE2C9gXc9LGZY+Cq55Dy3L1IwEws8Qt5/zwxQw/PRhcTCbSWBkgsWbkD/S+dBtFjNETne5RTSGaBhI67jMDpqVl46MUvUREi8L2x/ai2XoPcSnT91jIF+NeHFegkRASSbbUSN7oEaHMfgN8N3EGjgd2HTMI2TQA/6MR4f53/nE0MTxNov8E1AV76mHu+G9KZ+QM6ZLPeOjqRmIUrzLUm1HP33Vk8PgLpP2+kaWsfrdiJZxauxEPzPsOMWR/ivqeW4K/PfY6X31+PLUVVqIKKiGyP3/T6aL2dejmJ0Qi03XA0iK8PBfHVoSBWkhymbQvXESG21EjcRCaAJoQEstraB6A/jEjfRlHAaQNzsX5/NTuBblyrBzeUs6O9Xl/ceyJyKEKoyRFEApsAxksnMMobgIom4HgjvWfnvW6uF50IuesO0HoD9F9GzVCLNFhrFZnX08wxTUGrousa9Vo+EcRRQkkisu3kGNqTP+n/EmpoAkiDZ/fpN/jBt3v69+VKzDFphm1lqqevOOgRgEG3hOo2VUlcn0ZjASPC7ATGZVzux+gHLU5s2loRmxH+WWI63v3mKPbWKBNg4lo3t00EiDKqFTECZgjC+6Q21SCJ0gIqPDQJIbLH9NBpbv3R6mZ+u9jMHKZ1Bsxq5PRfu5TBI2Aq6lp4VQ8zubSKiGMt404jj1RfFwSO1bbwOgVmcqetPWqCHvA0Y8lohvJGuLOYiQS0yKNJ+vgdPj8BSN0bf4BsPYH7ZVELvjqo9lsJ1R8MYkOFxBUjXqD3JcLsAwSyz/Vj9IMWJy79HyI+OyzOGIW5H+3kL7TpqAesH3DTC4wwCYw2MKTwmwfKJJoh5eoQ/3NmcXULZjy7Fefd8QHirn0LqTe/h5vSP8GCJXt5fQGaRUwg0czdv8zfigvu+hDx172BlBsX4ebsZXhdX6fW81ek+K6oGtl/XYPBt76P+GvfwJk3L8KwKV/iq83l"
    base64 .= "DPbxRlpsCvhoVTFuz12KO/M+x0drDqOe/isoJLG3rBkj7/8ad0z+Ev81cQVW76zBkXowAVzb77fzJgI4FsSWUqXmvzyoej4JgUxbu46Pi4JYcSiEdWUSg2+ZRXMjw058ekjE5yb7MfpBixOXMdsJ5IZF57sxZd4KdkroC645rH6YTQIXeOth+MnhFyIBPUCypZQlPNYI7C6px6Bb3oPo+yxErzkQZzwN0fMpiF6zIc6YjexH1f8ClVY14/w7P4Do+wxE37kQZ8yCOGMORO/ZUvSei1H3rXDfNfhw5WGcfv5rdE61Q+1Ru/2ehZP8LJ5cuNXVHI+/thXi9CcgujyJJxaqlb/qWiSunrBMtd/xUfwu6wscqaO0t9JihgBu7y/3tMF35UGsLQ5ieZESBXgLg26AJ8Btoeu+Pgws29+CXhffBxqQc+Izjol+bfyfQTHxGeOdhLwweb83Z73BTgnZpxVFir2bWRvomNcC3BDAT4poBDBmgEwA2d3h961W4Jw5H1eN+wRPvLYV2Y+uRJfLF0LEPosXP1Crek58cq2+7gVcMvJD/O2VTZg061v0uXohE+XxBQq8vSX16HTx6xAJz0CkPIfLR/4Tk55ajxsyl0L0f06KpDkQKfOx9Fu1YOTTb30HEXgGImEe5r2n/ol09F++hug3GyJhPi4c/hFKGkL85470vY1ps50/Q4YNJQrgLzSoBlw6VnUtLjH8srpU4o21pTg5MQsiPivsxGdu8OPzg5efxWcOjQlkhkXP0eH4X8/EyuIQVhaDwTc/hkIYYrmb7/Z7wbo32OGRIYPxB+hBkk0tb5IY8Pu/QyQ+Cyf1GXy67ojbM3cX12P+B3vdFzOuGLUEIjAPImku3v58v3td0bEGzHt3J/sFdJz16GqIvrMhEufh7qlfuteRZD6yGiL+GYh+c/Hb8R9x3aw3vlN1gXlYvPwQXv5oP5FBivinZL9r38D+Y0043uxFAOQAG8AN+VndH44E3oD+xQGS"
    base64 .= "Fmtr9u3zQayvlPjL6xv5fUkncWLYCWQu8OPzw5c+Oac48emHRVxG2OkzBq99eRDrj0llo7Q6M4z99oj3ECKcIe0BqxGuUEQvoWsVAVQuoAYS16Z9CtHrSYhBL6HzJa/KmzI+lE+/tQMHStXCjmbo9p5pKyB6zoIY+Dw6XrQAt+R+gScWbMWu4jo+Tyt70fJvg37/Lvfokwc/jy37q9ne07rFdH7v0QZ0vPA1iIS5OOOqhfxG0txFOyDin4UY+BLumvoVfnn+ixAp82SXi1+VK7aWo5ZIpqMX48sYJ3BzqYrfI3t5EMujgb2fpEVt3WOPABurJW7KfoOygKD/boxJyMjww9MmxYnLeI0mI1BCZNh9/2AzwASw7Bf9yGUHlFkgJ9H08giHyAqF/CSgiIB6VHkT8MXWcvS98g2IfnMg4marbfw8nDrkBWQ9shpVDUFesm3b/mokXrcQos/TEIFnJavo2Nn4xbmvYdwD6rriqmZ0v/JNiMTn0OeaBSipblbrFNQHOUqobQZSb3wLIuFZnHLhQhypCmLuou8hAnMhhrwKkfoCxIB5EPFPYd77O3mRajvVTRqAfgP9ZnLw6BmQuD2ZAfaLBnpfEMv2k7Tw1iXGAXIAgc/3NqHHBdNp+luYF8sOZJ7lx6ZNyknx6dfHkB9wxhjZ/bypWLq3ic2ATQAj9MPpAZCfQA/FgGzCIRMPm63RGKRGTSqZ/jK1pA6YOvdbXHzXuzj1glchEuYoILo/iSlzN7txeVlDCA+/sAWX3vMPnDp0PkTSPIizXoDo8STSH1nN6xH0vPJ1iMAc9L72bZTVBnkCCOUFaL2CY3UhxN+wGCJ5Pn5x/ks8uWP229+z/RfnvIxTzl8A0X8+ROpzuGT4P+WhqmaUNqocAGk0SuTQM1hqgI/o3Z4w0Pt8x7rO7Nu9f32FxMyFm5T6p38NVfa/bf811C0D/vRzJy59D2eiOg9D/tyvsKVWslozvd8lgTYJyw60YOn+Fnx9"
    base64 .= "MIiNJUF8V+aZBCZCmdoqgoSwmxzJ4yEcbZT4/kgjPt+sVt8koPccrUPOY+vIYWNnrf/v3+P4nEjy1RZ1HXn7RaV1mPn8Fpw08HlS2ej3u7dRWh/CoFvfg0h6DjFnPY+lG9WC05QEou0Xm8vws0Gs4hH43ZtsAh59bZsyAQNexBNv7caQuz4k/0GKfrPkjTlLef3ezWUh1nbLNOFt4E2PtmXpvhZ8vq8FSw3g+4L4fB/VK7FJsLwohHXHJH51y1O8/kBM8qRwTHxmjh+WNi0xsek5Dv2FbK970evi+/HFgSasPIJIr/aA5fBoNUgPZ+n+IL480IJvilUGzJgDWyOQ41hUA2w8WItzb3sPTuJs/G3BdhRXNrPTt+CzIohUcvjmYeDvF9F6vnLY9M+lEz8HM+ZtxqHjjQzo0k1lOHnQfIjkeeh19QJe6TPvqQ0QfWZDJD+Lc297FzsO1aA+KLHrUC0u+OM/IBKfhuj7NNJ0ePnnFzYrJzDhWbyx7CC2H6zDL4e8rD//BYyfvRWbqyWT3VbbCmgjGmx9TGATAdQ2iM/3BvHZviA+2xtJAJJvjks89t4O/lt7J5AZdgLpVSI1rYsfk7YtiRkdYwIZR2PoFeXOwzF85hJsqZP44kAo4iEYp8fsG2IYItA+2cr1R4LYVqojBO00ljRJvPZpEUS3R1TIlvgselzxCgbc/DZOPvcViIEvcqyfPesbbD9cL0Xi01LEkX/wFLpf/irOvvU9nDJ0vhRnzpeixxO4ffJy1gzbi+vQ7ZKX2D8Qic+gw4Wv4Oxb38WpFy1gzUARQs8rXuFX3+j6ac9tgogjAjyDOX/fx07fg4v2QCTNhzjzJYjEOXj0/SImAfdaA75FABfoKEKgM/h6n+v3q+3yg8AXh0MIXPUgD0bFJE0KO3FpD/nh+FFKTELWvfSFRN9x8uT4DLy8ohjfHvMeggu6TQgfEUjF8YMiVbc/iFVEhhJPMxxqkHhk4XfofN4rEH2fVNFA"
    base64 .= "L0rYzGE7fl36pzhQ2cyziJ/7xz50u+AliD5PQPSaBdH9MdXT4+dg6B1/x5biOs7UVQYlPl5/FIGrXuOezskgShr1fgoi9mkMunkxlm09hnJaxYz+WPLRNRCd/wbR/Qn8eeFuBvr7eolhD2+A6Pk4RM8n2Ty8sLwMq0ooWeOBzwDbIO8N4tO9LXobxCd7WtxjU2cT4psqibtnfsyjjpT7dwKZR0RsVic/Fj9aceIyVrAp6DYKiVc9xBmtlUek58BYQPvDGtcB0irP7im0v+IAZRhDONAosWxnLaviYfetxK2FKzD24TV45dMiFDdIfjuJQsfjIYlviurwyKvbcPe0r/D73M9w7wNrMO+DPdhXDZQ0SM7VU6hG4O4ob8HfFn6HP077Gjdkfoa7pn+Fx97ejS1lQeypkVh3OBhaXxbCS1+WIv+ZzZj8/Ha8/W0Vvj4cwoqDIXb0pr26A5Ne3IHMp7bg6U9KsOJwyAWTACRAbfmEtgy6OVb7dK3ZN7KuQuKxD3bDodfXY9MkP+fY9Dv8GPy4JT4t2Qlk1dPsFHIIrx7zKr49TvZQ9QS/5+s/JjFq0K8abfm6WGJzlcT2Gont1RI76iR21khsKQthe5lKPJHsrZYoDWqhgZugxOFGiR3Hge3laqydhLz1zeUSO+skdtRKbK2S2FIleWxjxUEYOxwiO72qRLIXTkLhmOmpS/eHsK5csqwpl1h+SOKT3dSrFdC83dOi9t1jjwgf83UadCaAOqZrVpVJLPymnJa758kmrPrj09/wP/6fRImJSxsWk5hPX5D/PPGOKe9jQxXlBhAR6tg93qh91wZaBKDeYGsC147aKpKu30uOVYvyunU8TZEIRyMkJinFGkclXAzpzOeTcJ2x21b7xhkzZDXf9VMNLG1ZrHsMsK1kd+Txkj0t+JjIodsy9Qb8RZur0PvC6bzOMGf94tN3iJSRHfzP/idTnLiMv8UkFYRF7HhJS74Nv/9DfMs9RroP0n3olmP0"
    base64 .= "Gdu/llZ28r8VS2MYAG2isPgBtsUmlUU0/j4GXD8pLdVMYC7Z3YKPd7dgCQHbClxvS+ddMXVcT/dGAk/b1eUSb204jn6X/JmXziMn2wlkVYh+Ywf4n/lPrjiBjNcUCeifuobjxoyFWHFEYmWJ5N4b0ZutB6tI4IFrawV+8L5eZoMRAVIrQK0wizWICsX4nJ9U1me5qnqPZcc1KRhYDTptP9plAG7x9jXIH9F5LRFE0NfbBPhsP9jhm/PJPnQbPEWtApaYF44JZFeL2LQL/c/6p1ocJz7jTSZB3IQwzZkb8l+zsXhTBdZXSSw7gFbg+kE1gNphkQHbJoFdZ+r9dQSaB6zat4G371POmQc+gWNIENFLNYCGCAT6RwS+1gZcF0Xs3u9pB0WAr0okVpRKpD+5HCfTi6g9RoMcPieee/7F/of8ky9OfMYsIgE7hl2Go9OZeSh8bhVWlUqsPSbZeTJAR1OxLqjR6iM8aA2cOdaaIvL6yGuU3bba0CAb4I24Kt1W8VbPN0CeqIdHA97cY7738sMSayskXvzqCIb+4Wn1AkqfsZIGepz4THoJd5D/2f7blJj4jDQnkNXICxnR6ltdR2DwTU/gsXe3M+PJP/iqWJMhCtAn0gSuV80PU/dSHxEMsLYqjyBEFGkFtumpFuBGrS/ZpXr7R/Z5n7gawgf+0gOSnTyy9a+tKcMf8t/BybSIRZcRtLBFmHt+IOsd0WfU6f5n+u9XYjMGO4HsNWwSaNyA1tHtMQYDb3gMeXO+wtvfHMOqo4oMFEYRMb48rMKp5Qf19pDEFwdbyzK9XVoksazIqi/y6kw9tWXOmfMEBF9n3cN1uv5zvTX7LNb+Z1rcc+aYrqH76DMPSXxZLLHiqMSqcomVZRIffN+Ah97eit+MfgX/kZyt3jzul6aBz66kjuN/jP/mhZaVycp1AlllDmUNA9lh0X0Uh4unpObgnFuewh+n/R3TXvoWT324B6+uOoq311fg3c3VWLy5Cos3"
    base64 .= "VeGdjZVYtJG2VXhnk6ojobq3N1bJRZuq5OJN1XzurQ1K3qZzGyolX7OhUt27sRJvrq+Ub26ge6r1Neo8t7+pmrbyrQ0sdh1f99ZGblvyfRurQG0s2lgNao/a5c/V99H519eUY84nB/DnhVsw8sFPcendz6HbuVPVQti0ClpsephNZSCLViJ7ScSOjfM/vf89JXZCz5jEnBlOfFYRD2cmTAzT7GLRY3SYIgb6Hzz6d6+Tk7Loz5vQcVCh7Hh2oewwMB8dBhVosfcLZYdBk2VHkrOVdKDruZ5kEp/vMKgQp9L1AycqGTTJEqrPx6n0GQML0JHuGUj30efqz3aFrrXuG0TX8z1UJzsMLKDPdNsk+Y+UbPWvp7SYJP3GLvRn1hPCgn4/O3mZNU5C9ksiMWOw/3H97y0pIzvEJGTd5sRnvukEMovpFWdOdND8ggDNc88Oi36ZYdEvKyz60T5JVljE0rFVF5sbFrHmfI4WfS2LacPcmxkWfTPCoh8JnTPHmV47fe3P1O31pev09W6b9rH1Oe69+nvQbwkQ2fP1b8wNxwQyKp1A5icx8ZnpIpDZz/94/v8qiRkdRULuRTHxmROc2PQnnbj0RU5c+udOXPpKJz5jDUsga60Tl7nWictY68RnfuPEZa3jfZbMtXxNLB9TvTpHdXHp65y49G+cuIxvnIA+F5++xolPo3NUT3XqvJJ1qr3M1ep+faw+2/vMgFu3Vn2G+S76c+l+/iza8m9Z5MRlPi1o/D4u+xoRn9nD/xjaS3tpL+2lvbSX9tJe2kt7aS/t5V8qNCX8R5oW3l5+CqWdAO2lvbSX9tJe2kt7aS/tpb20l/bSXv7V8n8Bete6qWWpojkAAAAASUVORK5CYIKJUE5HDQoaCgAAAA1JSERSAAABAAAAAQAIBgAAAFxyqGYAAAABc1JHQgCuzhzpAAAABGdBTUEAALGPC/xhBQAAAAlwSFlzAAAOwwAADsMBx2+oZAAAxCBJREFUeF7t"
    base64 .= "vQW4XFWWNnyqgO5phQgBQuRa7k2C0zTtTXtP27RMd+Nxz5XcGEFbcGhco7hbhOAQgSRACK4hIe7uV2qd/M+yvdfeVaG/+b+Zb2Yute+znjp+Tt0677tkr712khRbsX22WibeUGzFVmyfnVYkgGIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtmIrtv/q1v0vn0u617dOqoa2T7qN6JyU11cklcO7Jl3quiXlw44gqRjRnaRsxJFum26nz5rudLwep9vjc0vrj6JtldV8fTxP9+M63rdkVBVJ1agqWi+rPTKpkvNU6Li6qqQz7h9xZFI58uika+2R7r54Dn7iNVFwHQX343l4vj3WCh5fVVdFgvv13ngO3k//N/TcNd15fTSv4yeu4/fDc/D76rPg/tLhlUnXMZXB97XfH79z1+GV9Nm9viKpqitJyod3TMpGtEuq+nwlSf6yf/zzFVux/fN2TN1B+5fXfStbOapfpmrUpZmqURMyVaMmZypHzsl0GflBpkv9mmzF8E3ZLsO3ZStH7M5UDG/MVAxvylTUN2e6DG/OdhnRnKXP4blsRT1JpmJYs5d6PLYx22V4U7bLiKYsnVeP2/k4XO5Sn8t0GQayDY+n62crhjVneT9dJ0v3HtGYqRzRQM/RZXguU1kP2Yphcl+8/7CmTPmwRjoen6lyRJqtHJ7D+9NzdxlOz53pMqIRn4fuzefifRr4WfHe+EzDc/xseu16PL4h02V4g3wPfOZm/p/U0z3d/4b34/H0/HwvOq4pUzHMX7dLPT5bc7ZyREO2"
    base64 .= "Ep9peHOWr0HPiuv0rFUj8L57Ml3wc+SuTJeR27KVo7ZkqkZtyFSOXJ6pGvVepnLU3EzVqEczXUddl606qybpOvJnScXI8uSkIjkUm7bSsw9Jqkb8JtNl1FWZqlEvZitHrspUjdqb6Xbu3mz38/dmu5+3N9vtnL2ZbmP2ZrqO3pvpOmpvpmrk3mzVyL2ZyhF7M5XD92Yq6/dmKoftzZLU781W1fMnrncZtjfTpU72DaPjs3IOHqOf2So5v6p+b6YKz8FjUfRafA/dTutVw/dmq/BaKv6adBwJLuM2vK/eK7q3W/bX0XvH4p7DfWfd55/XL9vv4b8fPTM+u7uXXFe3q3QdwULH8vPxPv7/+98Ajxm5N4u/TdfRe7PdziLJdDt7b7b7uXuzR5xPQr9h1chdmapR72a6jrkr223MoKRq9FFJkmTi16LYWnI7YmR5UjWyJlN11hOZylEbMwjw7ufRC0MgryJgQyj1IrKM2g61dJc6yFQOI8nip1vn/dkudZCtrINMl1reh9toPy4bqcTj5HyRLB2r99F9en4B0X1d6iCp0OvYc+39+Np0fbw3HmOuleSd46/P9/D3dNev0O+IgsvD0kyX+hT/B/R99DvSfePn1/+v3KOqHjIkw0VkP30Oh2wVS/w7ZatGQEalq1/O4nLXkWmmGxLE2UwKSPBVo3OZqpFvZrqMvizpOvJb8atSbC2lfW3AAftVjvxtpnL0w5nKUbsy3VEjnLM303Xk3kxVfcovmwIcX5rhDHIFfdUISAwZhACpTzOVI9JM5fBUgR+KBZ4HVKLbHHDw2Po00wWv40HIx/G13LIBva7jvgSvZYHoiID3JY6I7HUYeO55ZJ8C3X9XvZf8X+x3xPvQfd3900wFfhcUJAIUT5Z8zQj87pnk/6j7HAmI6G/iPs2yI4CRkO06ksFPZMHbMt14e7arXm/E3kzXs/Zmup/Ln1VnzctWnT0wqRzeNn6Fiu1/Y+te3zpbNWJEpnLkO5mu"
    base64 .= "ZzPo0XSUF4NBhC+mgp0l6TIckvI6SEqqIek4BJLDB0Fy2CBIDh0ISbv+kLTtK9JHPvunSdsBKX/KvjZ6THysLlvpmyYHD0iTg/ujQNK2H29vI+ccbK/TD5KDRei4fnwvPFaPd88g2+x16FpyX7dujtd7qOh96NnwGQfi9zTX713g++D2vmnSth8LnkvLeD+8Fl5HpT8k7eQ+7QZA0m5gSv9j/Y60HY/BfQPwOYzINpRDBvLvg78T/mYlNfwbdhkOma6jSLJIAmQRWKtCLIquI9ll6H7B3kzXMasyVaMvo8Bisf0vbGUDDsx2GTmSAkJdUdOTaY9aWpnfaJNhZDInnYZAcqi82PhZVg0HHXsWlJ/0N/jun6+Ff+s/Dk4fcTcM/uujMOLSKTDm8qkw5vIpMPqyyTD6silw1mVTYfRlU+EsWlaZDGMunwZnXY775JwreBn3j7kCt+HnNDj7ymlw1hV8LB6H+/HaePzZVz5On7jPyRV4rWl83KWT4Sy8zuVTU7qGXIevwcLXke2X4zJeg/cFzyzPKNeDs6+Yhs+YnnXZlPTsK6eR4L1HXToZRl3yGAnd/7IpMEpktPxf6DtePjU9+4pp6ZgrpqajLplCctZlU9PRKHjtfzwOZ//jcX7mKx6Hs/7xOIy6fCqMNNcbddlUGHX5NBhNgstTYTQdOx1GXP44VF84Ffqe8xCcMuwO+EWfW+HEf78KSn54EXzl+HPYMjp8MBNE+wGQlA6FBIlfXQsGv4i4C91G7yUrsWr0xkzVWX9Nuo88NH7Fiu1/aMtWjRiU6TpyCZt1o/bij00/OLE9av4RZC6SdugwhLVHyRDo+J0L4Nd9boYxV06Fe6e+BvNeXwLLVm2G7TsbIE3T/wmCLd4W7/9nx/x3i23xvv8UgTSF3c0prN/WAB8t3wyzXlsC4x+eD7UXPQI/Ou0aaPeNcyHpPASSQ/pD0mkoJEgEFCMQq7BKXBNcxmDiERfszXYbsy7b/awRxYDh"
    base64 .= "/+RWWXt0tnLU0xS1x4iw9SPFbydN32EwmZUHVA2D75x8HVx007Mw69VPYNO2PXkvE0ouTaEpB9CYy0FDs5c9JM2wp4mX/bYCx+kx8hkfR/tJ/PX8thzs/k+SXY052I1i1mPB/bsam/1x5vjdjcDHybk7zXm4jLJDZGcjuOUdDUYac7C9gWWbfLr1PbwtENy2JwdbI9liRNdpXwPANrx3E8BuSKHR/JbNaQrL1u6AaTM/gPpLp8BRv7wSks7VkBzSj5QAxWhs7EGIAYkgi0TQfczMA7qOOj5+9Yrtv7llK0eOyVSO2o0+frYSA0820FXP2h4Zv/0AOPJnF8Hfb3gG3vpwTZ7mcCBvajYg5mUHUFoWoNKnLvvtBHS8hgFxeE4+yPOv5WV3EwOSlxWouK2Z9un2fLDLMY3NAlq+jgW7X28W8et8bnycAr45IgBe39mA0hyC3kgh8CvInRjwI6j5s9kTwe5mlj0oQgS7m2GLru/OwebdzU5w3+bdfNzOZv6t8TffvicHT720EHqNvhdaH1sPSZue5Aq6wKILPo6AbLeRafYI7BY+uyHb9ayz4new2P4b2uer6kqyVaOezXQ7z2h9H6FGPz5p2xsyZdXwmwETYdoL78OexpwDPWp21OIO7Apcsx5raSKEPNDuA7xqIbhj5RrxcfsgBQaz0cZuXcHPIPfH5osHPYPbgjkEtQV/ofVwHwI+AL61AkjTKwnIp2y3Gt+SwTYEuNX68WdABkwIzhoQcLMg4GWbbidCYFLQbbi+tRHIKsB3YfGqLXDhTc9AyXcv4MBjSbXrSiQ3QQXjA0dgoPCsp4pBwv/Gtl9F7a+zVaPWYL9upnJYykE96aZDUx/Nus5D4E9Db4N5by7zZiCkAkwWD3AFdj6QLRnEYNb1fFIIgWyPjffrMXSc3CMEvCw7AHvwB1pazzHaPw/ocr1Q48dgt+ti9pttXvPH4Md1ECtgX9q/GbbvaeZPtQQira/AV8AXdgG8tvca"
    base64 .= "3oI/JAIlADpuN8h6DjaJ7Mzx+7F26x645Jbn4OCvn8NWI75LGjAmt2Ak5xRgLkHXMcuSyuHfjd/NYvsvbtnKYfWZqtF7s9h3a/rWCfwYzW/XD3502vXk2yvwLcgt0C0BxKCMNbXz4Z3ZzSArdK7fxmBVUNO6nmM0PoJyj9XmeYC24GQpSAB5Wt6CPAS6u2aDBX8h4XMV+PaTgd7sAE/gd9qetT8CHY8hAlDwi0lPmj8Ceqj5/f48re9MfNHujgCaYbMlA9H4SgAM/GbYtAslR7IRZXczbG/m92XR6m3Q75wHISmt5mAxA98LWQOUPLYnqRz25/gdLbb/orZf1fCrKdCHKbtqllFySS31abc7/iwY/8C8APhotivwFIQeoOgGWPNb/WoL6hjgCuL4WqHQdfA4uq/R2u4cQxKBZveAztfYIaAtCYSA5eV84sBtsVa3+0KQxwSA/j0JHcPans18BrvdxlrekoCxAhrE5Heg9z69+vsxMcTgz9P0gf8fAR7B7jQ+Luu6kAAtA2zcjUSQg13A78+z8xbBkf96OSQHD+RkMJdhyMljWUoRH7M3qRpeF7+rxfaf2v6S3a9y+O2YrMF54z5Sm5TVQnLoAPjD4EmwZNVW9u8BXIBMgVbIRI5BW0g8aYTbVLPvS9z9gnsLGai2d89i9isQxYe3QCVSiICu38UC2BJCSAJCLOZTZWdDc+rWnVUQAV+CfGjuc7S/sLlPBLBHwc5mfmHf32v6kAA06Bdqff6M/Hwb6IuBL7JxVzNpedb6DH7S+rLuSEL34foejBemsGF7A/Q+637OIyipkSxDk3mIJNDtvL3ZLvVnx29tsf3ntGymS/1D1LdPueSSVltVD0mHQZAtrYZrb3vRaX0NvvkIudGUCE4DGgai19B5INZjAw2ugI5IwWn7fIJxALfPoqCOhIDa5DW8J4CQMJQc7LKC1hKBJYPwOvnbGfwKdrkmkoEQgicCJgAFu5r43hoQ4Kvs8RZAIfPe"
    base64 .= "kQBF90Pg87JdDzW+Sqz51cxn8CvoPRHodjb/lQwMaezOwYZdOecWjH1wPnyx20hIOtQg6F3aMXcXjtybxUFkFfXD4pe32P4v234Vw+4gfwu7+LR/v2oYZey1/8Y58PRLHzmtH2pgD/pYu7plo5Wd1iZ/3IKVt7trBsRgtL3pqrMgV3LY93NE4DcSb/PnKejtZ74UBrq/jj2XAE9mvAd5GOTzBOD9fg94G+zbsceb/uzzG81f0O/P32a7/lDD67bY7Pea3/v6ztw3IGd/3wKftyPI2RpQghBSEGKg/bvZGnjxzRVQ9oNLIDlsaJqpGp1mqkal2UpMIqpnEug6Zm+2vL5H/A4X2//Plqmov57y+CvrUp+oUUf+/tG/uBQWLt8kWh+BZjWyAb8FugW2MYEdsCxIDbCDT+ezm+OtKKCNVRGcQ1JoncEY79dt9KzyHCHo900Aocj1nWvh9zltH2l53BaAX0z+fLNfCQC8CxBYAUwCeUA3/fn5BJCv8bcasDsrYI83+Z3Zr4A3Wt9qepKd/LnB7hdCcKQgBICyfmcz5RAsXrMdjv71VWnSbkiaVI2iwWDZquHUE4UxgWzVWWlSWfe7+F0utv9gy1YOG8PgHy7DSmtZ87ftA9/4/dWwbvMuAn9s6gda2AGSPxUIFqho8hIwLGGI5nbXCgAsACcwYawBJQStBvbQknBk5EDunye8liEaXTeg9efodgGoPH8s8Xf2nx7sjgAMSTgLgLbLegFLIN/v9xaAB7109+GnLuf5/gzsGPRIDi7Jx2h9n+QTav3Aj2cApxt3NaM4C0AJgAC+sxk2CAmEwGdS0HVHAEQCOcouXLJhFxz/2+vS5NCaNNMVLYGRaRa7Bylp6Ky92apROw7oUn9M/E4X2/9h269L9R840o/j89Xvx0h/P/jWH6+FTdt2O/CHfrWIAiYAlQWeEEFMAIUAaUCZDzBZNgSh6xxrsPvkfrrNkk2hZ3WkEh7rnoP88hDQeJx9Ri/6"
    base64 .= "PUX2QRooIeALgT+0BgLT3/j81v+nbj8TELQEYE3+MOhnge+XFfS6XQnBRvXFnE83CQkoMXiwM/hJFOw7zXYL/p3NpP1JdjXDup052JOmsGLTbjjh329Kk8Oq00zXs9IsEgHFA7CLkHqqPkjKzjowfreL7Z+1qvqjMpUjdyQIfh1Hjpr/4N5w3K8uhY1bFfxeu4ZAyANMyqDxWpDWHcBikHhgKWDtNrtuSYO2UfCO9wckZI/NA7rZZveZTL7gWmrCk8+e/0wxoD9NEMDxOWwBhKCn2IDx930soJAbEJNBlPSTJxz1Z/M+Brz079u+f/L7rRWgWl9Bbrv71A0IXYGQALyJz2C34Fftj/vkUywBJIFl63dB1U8vSykmQAQwiqwAEsoYHPlQ/HoX26e1r/3li9kuw98i059SetHsxyGdA6H8pPNh2eotDH4DpH/+4pvurQjEAfjDc9w2PaaQqZ2nlc21/HZjVSjo3Xa/jdYjAnDWQ0QK/nnjZzLrcYJPgee338ma917D836n9Sn6bwOAAv5o0I8Dvmh/Bb5PADKi+QAx8C0ZFCAAdQnyov0u4Ocj+rRfAe+0vlgDO5vTkACYBFTr43HOAnD7crBuVw6a0hRe+2hd2vq489KkY02akCsgJNBVxg90qe8fv+bFto+2X5e6W7I4hr8Si1xiwK8Wkk6D4aCjR8CbC3kAD4PBau7w5cf+7J0Eeg8SDWgpEPTFduDWYxQ0ogHdy28/3b08ePyz6HYLtvxjLRG4T2cBeAvGHe8shvzv7EkwFv99C23n7xOa+6rJHQlodp9qfgI6H0ckYM5TrY+BQE32CV0Ar+3DDD/v85Pfnwd6kUDzR0k+RsPrut/mJSYA0fTp+p3NKBHI1exnwMcEgOeiO4Dv5CMzFqYZLCBTht3TagVgzwDWohi1g6onF9unt/261P4SU3wpt98N6BkKyaF94Z7pb3nw5yXD2Oi0DWDxMcE+1WpCCB7kel740rvzAwmvzyAz"
    base64 .= "gCsANhLrHshz52t82a8kZ7IBGfzxPQoQoSGy4BlF7PcI1l10v8mA3/xvzbGhyR92A+ZZAtoNaMEvuf7k65skH43y51sDNthnE31s0C/qxxdT35n+GNFH4AZ+PwK6KSWNvhP9+5AAgm2OCIxITADfzfNvfoGrFFUiAWDvgBQdQSugauSs+H0vNts61H8h02X4Qgz8UW07qV+HJadqLnrEdfU5Xzt+md3Lmq+9WFvZ7fY4/+LruvZx22P0Gl5DKigMaUQBsxio+Blr8hj8nhAKxAoU8MYN0GPz76XbCpChBXIM7vj/UeAcPU4tBfqfmNF+MTkE3YGB9jd9+4ElYEUsAZfm681/5/9rOq9qf0cAYZDPR/qNJWA0e0gAzbB+h9/mJQfr3Ha2ANbuaIYNuwF251L4Ua8JkBwyhAmgCnsFRlJcgAqRVg4/OX7ti01atmLYX6h8FxWQxAKWNTSi72u/vYoi5E2QMmAkjz0GsDdbc6kHrH0ZIwLIA71fz9dm+qKLUFabN4n99cz1DegIjMYMt+5LHvgLugPRNloOA4ohASjYjYb/NGAH+/KJIljHYyK3If9/GvweQgzSDRjEAiT4J8k9YReg7Rmw1oCJBUQEoAE+b/4XIgHv02sAkDS5gJqIQAG+o5nAvXYfwFdSwGPWbG+mEYXvLt0MBx57Tpp0rhUSkC7C7liWfPhCVHTxu/+Zb58rq+2S7TJ8F9ell2q4nQfD5yuGwmvvrSLt719syHtpVQPlbTPgzwe0Abakqfrtep49x24zZEBg2gcBRBF6D1RjDdgeAKPRNf8gyGxEC8gRQCj597BE8E+EQG0+I9Fr0PWi6ysZFL6f/X/y/83GBnwXYGQBFJIoFsAWgHT/kdbXT58IVIgAVPPn+/ehye/ArwSA4N8hoNdP1P47c7BGjluzg12Ba+55BZJDB3OSEBEAxQNScgW6jTgvfv8/8y1TMez+TNUY7vLTYb1tesO5105n8Dflv5QoceQ5AKoL"
    base64 .= "aIXb6bw8EO9jm6SzhvvDz0CbKgGpVhT3gIHBlkugxVWTG3GAt8VBdDmoRxAlPMn1rOnvAOm0vuTv6zb7/3TPbojM7WfSzScAITiKU0QkIOtKEPj/ovvL/86SQB7YC4rV/j4PICAAEd/l55d9t14YyLMBPUsACGj6FBNfiYBFTP9dSAC4Tz7xursBduRS+PYZYyFpX80uANUSGAaZbqNwApOtSddzDosx8JltOBUX1sLPqumP9esPH5xW/fQS2L6rERpyaf4LmQdI63vydh2Gmi+6T0TGpwfg3ifwmRTQfMVPZ/bGms+BSwggCBDGgT8FM9YHwAIlAA1N4KsSaVkyW7wEBzsFhUMiNyGKCcQA1+9TEPz63EIY7rkbrOWhhOUJjZ4ltkwMEflral1A7SFQNwDr+XnAO5dATf+4RyAKCGqfvyT/+G5Bl+lnzP0gqi8E4LZ7ArDC2h61fAh4t83tz8GuNIXnFqyA/SswiF3LAW0dw4LVhruO/EeMg89sy3SpfSKLGX8VNYCSlFfjIJ/0waffIe3PWt4ANgK9NSn/Gfh9RNprIT5e9/mkFXc8gd0SgScODyJLTv5F1xdfgWj9ey7+oRpfAC4FShqdNIvkoKkZ3DauU+grGAWgE4AGBGA0e6H/pRKA9u/rs/vnNiCPRkDSs9t6Cma5MBHw/8T/HmFykGp7b/qbbsEoDrCZhvGaLEAGeorj+m23oLUAbIQ/XGaznj4j8LOgqc/mvhc1/3mfugFrdnJ+wCkj7uW5E6TQaEKWAJauG7mFJjL9rLf9K+q/SXO8danbm6mohgwG/tr1ge+eci0NutjTnPoXVU16N6xUgRtFmTXYZEjBH6f7zcunGWqB2GsyAci21BOKB88O2k65B97cjoFkuvcsePDTafqmHBUmBapb6QuWxoL7qVIxnWMBaMdERBaA0fb47I605PswAegzs+a3Gl2fU+/RSJWSgaomx8/nnzOFhlxoqai7QJaA+d1cr0BD/tgA"
    base64 .= "Nx7AZQQK8B0BmIQfk/hDFoHrDlT/34I/3xXwLoAx/R24FfQxERhLQPZva05h7vtr4XOYx1I6VGc9YsHitVX1o2I8fOZapnLYHVn0/aXbj7T/Yf3g8ZkfGu0fat4AwC7TzGeY+cyzmAAsceg1dJnXY60UkIJxC/RaDky0rKPgQnNaQc8+OkfuHeilzBhp+JwvVoqybv02ePfDlfDqm0tg7muLYN6CRfD2Bytgzbqt0Njkj82BWgZMBkouCl7bDWgJwBOZ//8qKTjN78DPVga6HngfC/o9DU2wYtUmeOv9lfDKm0toPoXX3lkGHy5aA+s27Qi+E5IUpV+7+ID/TcKEIP9ZUPObZCAEOhKBzQbUIKDtGSDfXwf07COxR7v09JOBnw/2fQsfu5qEBw2dOvJemmwmmMaMlN6wd5LkT/vFmPjstIqaDtkuw7bxDLYyf90hfeEbf7yKuvx2N/thpQ6YAmqbXurAbvLKiQzc8dY6METgCMBcN+8e5jh3H39NHyuw5rTX/hoIYzNawC+mvzP1m5odQOa+9gmMungyfPP3V8Ahx9XD5yuqqV590mkAyQEVNXDwcaPhmJ9dAGfWjIOHHpsHuxuamAhy4h44AsjPEVDrJCQADdLZgCWClEc4xua+avbJT70FPepugyN+eD60OrIeDsBnxSrM5Tw/4BeqauGwE0fD90+5Fs65fCq89MpCTwRiCdB9JTDoewOkS1BzALQKUDAeQIN/TQx+kiav+Y14C0Cj/p4I2BpQv1+79tgKUH++kLZngDfD6u2ybbseY47fmYMdkMKMN1bCfuVYqNZUq8YZk6tG7k0q6k+KYfGZadkudWdj8QRbwz9p1xcmPfIyvSTe91fgRuBXsMZ55VGqKZFBnnXgyUAJIyQUQyyOLGJS8ABiN8GTgY0JhKa0B78KftftOxuhz4jbIGnfD5LWfbmicQcE/WBISoYyCXQezDPadBgEySF9IDnwVEgO/DMc//NLYOYri+k61pVw"
    base64 .= "frjxv5UEYgvAuwVCWEoi5jromuA9Fry7HL7z2yt5br6DelKWZtJxECSd8Tlr0qS0Jk1KqlN+VpyvbwAkrXpCckhP+NOA8bBy7Xa6jncF+P9ncwI0+SeMAYRj/zUG4MCuyUBO+0f+v2p80f7q7zuzX01+1xNgzX4LbrEKdjanCHLs/1dCcMfQthys3smTk/xiwCRIDhvoZ4nG0a3dzt67X9Xwu2JcfEban/bLlNe9lakk/5+1f8fB0Ol7F8DmHQ3QAN73dxrbihtEEmr4EPwMenqpdscEoCDXa/ljlTCc5g9IR+8V3tcHCQVIkf9vo/0a6ENB872hoQl+3uMGSL74JwZ5eR3NY4Ap0BmSavkcyvPakQxmwW3tBsIBnQfDlKffIGChK8HuAANXn4HB77W9lbznzeuOZM3/3kdroO0RdZAceDokZTUkGXwefA5ar0szGPUuqyUiyPA6JKVoxQyC5MBeUHXS32H5yk1s5QkB+N/augLhsGAy+dUScFmAJvNPo/5RARCX/CNDfdXsd/39QVIP9+tz1x4LgtmC35HBzly6enszCoPdCVsGq7bnYNWOHDSkKdz75NuQHIYlxjHBDUe2YjHRUXuzVSM2fzZnIsauv4rhnPWHddfxH9OmJ4y8ZDJrf9WsBbRzqO2FBJyGtsC3hGDXvZYPj/Ek4AjAaP7QDVFiEu1vtClr1HxfWrv60E+3Pv+1E56D5IsnE0gyAioypQn41QL4agYafdakmdLqFNfp+PJaSNqeCR2+VgubNu90lkAYB5DsSemh8OCX53XPypaCNf3xeTHgiGT141Oug+SrvZicENQEfnwmfVYEfW3KzyhEUIbLQ9NMCRJWNX3XnsMmsiuAMQETn2ASZ7GxgLjij3cDjMZ3Nf3CrEA/6Ee7Ab3fz5rfd/Op0LoL6IUmv2p6B35HAM2wSnx//uTl9XtSWLGlATp+/6+k5DgGgAQwArLdz9mb7Tr81BgeLb5lKupvpMQfmc+eXqLO"
    base64 .= "A2DuG0vJv3Qa3ZiGFsB5ElgA9kUqRACq5fnlyieAUKy571yCCPBMAhZQAiTx/a0fjd13SADY8ONrv76E6hyQNkVAE5hE82NNejSpEUy0jCSAgKpBYAlhoOk9EJK2PWDaszxgSi0MNuPjnACr+Vn7WxLwXX5MWPiseM13PloN+3XGCTWHMODRLXGkZJ5NQS+WAD0rEVZ1mpRVp0n7gdDhG2fD5m27KZiIA52UANDt0/97GARU89+TgAsEOhdA/X8hA0oI8ppfhWIARuM7AnDZfWHyTx4BqMmPWh5BT9pegL89Byt13WzDugGDL5zMwUAEv9YL6I6jXkfcG+OjZTcc9FNRtzTTZYQngPYD4JhfXMjaqhmHkjKoCoIzmjFGt8XA3de53orwJmbBY3FZYwSq/Un4+UICMNrfRP8ZUEIAMgUZRvCbBFRLVmyCL3UfQb6+Ap7NfwSUrJeiOS1gIm3K+5JSJAD8RMsBp0DrBTfc9rxzA+ykJvR/DSLvnrCi583tbsrldktVZbVW8JoPP/EGJG3O4Ek0haSoe8u5Jbyslol3BdgdYHKoSTFW8MWu9fDRJ+skFuDzA9SycgTgxgBY4IeSlwKsOQF5roAfA2DTf70r4CVwAfZBAAR+NfkNEcSycnsOtuZSmDbnEyopzrkAMj09TWc3fFly2F++GMOkxbb9K2q+ieZ/lvr+ZcRf2z40Vz2+ECEYPVgtMLlarP+k5d0W+BbUfhsB2JBEPgHYa4TXCUlAX1Zr/pvo/6eY/whMJYDZryziQBkG+sTkZ/CIJaAmP2lS9as9SRAhSOQ9aX0GXDPu6YAAXI9A1PWmiThe8zvTnwhgT1Mup1aEEsC1E2ZA0qoXJGjKI+k4IpIgpQO/xCvKapkE9LmFBDAW8LnyIfDeRzLGw/UISA0B8z/X9F/b7addfygcAwj7/eMqQAh6OyaAo//eEgisAeMShN1/ZPIb/17NfW/yM9hj8LOs2ZXC8q1NUPrTyyHpXOtm"
    base64 .= "rM5UDU8xCS6pqP9mjJMW27JltaMzlWf54B/2/3caCM9IaW8CWx4IQ62vwLXVZLWenH954m3enA+uQ8QRA94f4wDvltVC8RorJgAHKEMArP2bAwvgzkdeIc3NZr8V1u4MdNb8BB76REDpMaJly2sgaXM6TLiP50ZozElPg7UAnAtgewLirr9cbndjMxEAnscZiPysw9GEPah3SAAUC8Cov1oBHKtgIsBn9G4Auy3VadJxIHy5Ww0sXrqBrmuJSf+P3grQMmHe56fkHwW/jfxH4LeDgWwiUNz3H8QDXBDQD/JhC4AJgIGNZr0QgFoDBTS/lxysEDfgTJxc5NCBPi24aniOkoK6jBgR46TFtkx57eOZLpj6K9q/8yBo/61zYN3m3bAnhwTgwadawGtqC35LAiHgdXKJmDjYpAdDGPxp7xUQAL+IqQU9V7sJrQGnTWP/3/n9qk05tbdZAoBnXzkNkoOQANR/xqg5WwAMMNbyPrpufGuV8jokB0gO6QGPPbXAWwBu4FBIAmqhaK6/t1YobyC3uwkJgIQIAOMUeM2Th0yApDU/q/r8DHYGt7oC/MnmPn8PjQMIeXUcBG2PHQ6r122j6+qzqWtS2A1QK8AH/uxy2AWoQUCfAxCmAsun6Rq0PQKOAIwFEJj55Nd7gKufr/6/ioIfXQCU3WkKtzz8GiSHDKCegITmtBye48lthz8c46Rltqo+X8mU1azMVNRz7j9qrnZ94df9bqGXAYHmgeg1gAO1qSHvAC77ud9Y95vjxDWwpOHXw+vZ/UQEeRo/1vpea3l/2kfSURrYnCaTWjUqhgDx+/6mz60cGHKaHoGOgMbAqFgBLvKvUXUWTwLoLtRQN9uL8xexBeCyDNntoEIqLg7gQe+0vyQMieYPnhcbXvPbv7+c0rQ57mDB7nom/Lp5RrZY2BWg9Q6D4LDj62H9Rs4HCMlJCEDIV38j1w0oRKDmv40DODLQ7kA1/dUVkLH/ricgIgDNAVDfP7QA"
    base64 .= "whhAQAAG7DYIiKLgR9nYlMLL762Bz3XFAUI1kHRRN2DU3kyX4e8myV/2j+HS4tr+ZUNPQI2VKa/ZmymvZgJo3Qv+esMzYv7ng9UBVdJBPRH4/TxVtB1Tzvs5e8wTgQc7RNeIiWUfboD0U+cTgO/6Y1BJ6qwSQFMup9pfTerdexqh4vsX8Hxz1pwXErBaVbUuWwXeClB3AIOIX+4+DBYvZ7Ma7+FGELrRhpoU5F0UY/qzpaBZiqL91f/fsm03dPjGOYARfEsAXiTI50x/mw+gboAEAw8fAIcdVwfrNwkBNOtIRp+joBaAjwMoCSjoJRZgScGNBoxFXABXB8CnAyMBOPAHohZA6PsHMQArZB2oJRDuQ0JAFwCTglZsaYKKH10MSYfBTABEAhgMr9+RlNV2ivHS4lq2rLZnpmLk3kx5TYoEQEx4WB947Nm3mQDMcFACsMkBZ0CHnwpeVzLKRI1tDrm9pge5AX8By4K7II0rYBJ/4uDfvrS/EIAAisGv5v/bH6yE/fF/gBl0avaTNkegkFnPgAo0rY0LqODoyb7Q9Qdnw549nBaM9+BRgyYzMO4RMMHB8Fl98M91AX64Cg7AZ8Wp1zU24cAv/f+k5fV5DUGp1aJkdfgAaHdMLaxdLy4AWSecdoz/Ox4qrODX39unAWscQKP/ahl47R8TgLoAthdAYwBG+9MQXwa+A7+L8ms/Pyf3aADQAz0f/F77N8PKbUwC2yCF3w4cT9PXMwFgajCmwn9G0oIzZdVXkv9fjuY/5rkPhc9V1cBbH66CZrEAHCg1L9xofwWz5ovH9eJVS9igkSeAQkSg1kG4z2t/TwJqmuab/mHar2r/AFRG+ysBjL9/DiRtMKkG+/JZ8/vuPgMY1fw+JkBWAFsC3FuAqcFH/fR8oIGEEgNwGYE2FhAP03XbeU7FGPyarPTw9AWQHKyxCiUAn6fg/XzaH7grzn1hC4CSYb7QpRoWSjcgPx8TQBAILGANBsFAYwkQAQSm"
    base64 .= "v9QB2Cnmv00IMpmAYTJQPPBHtL9qfvb9KfkHAW4tAbYMLAFoPMDHBVZs4zoB51z3DGVvJl2GKwmkmBOT7TKy5c8nmCmreSxbMcITQMdB0P6b58KqTbuooGIAfqP9CcSGBAICiLR9uC4vjbUm5EVSImELIHzRFPR+ed/aP69wBhGAmt1iTlNEnQkA//DF/9Pg8eT+MIjrmAACbWn8aBIBu2h9DcCRWd15CBzQeQjMXfAJWwAUa/BmvO8SDJOSvHD3pAO+nI8DjPB6oy55FJIDe3rwuyQkIa/AWtHEJf0ufp3iG9gXfnBvmPYcW31IAEpGFAfA/29gBSjp6+9oCcDEAUx3n+3/jwmANP8O0wVICUBh4o/z+wsRQIGof6EAoYJ/xTa0ALgnYCukMH7KOzS7cFI5AoOATAJdz8aegJZfKixTVvtKFhOAyP/Hob/94YR/uwx2NaewvRHcYA/3aQEs4vLBHUl4zeAltATyCIGuyeve/LddjmEMII8AbGktp/2lfLfTrIVBhS/9ug3boe0xI3jAj9X66jPbgJ+SgSEF7g5EK8CZ2JC0GwA/PpODqSkA3cuTgIxBMLkBpPGp+pDX/Py8TFR4Ll0IUjjx3y6jYK21QjhOwb4+bS+xvQKWuIQgHBnUpMlBZ6Z9R92VYnP1AoRA1aUiAghcwsjVo6xA8ASgPQGx/+/KgJtuQB0QhOA3BBBo/8gCsNqdAc7LQgw+CLjD9Aag6S/mP35iIPDp+csA57nk0YEyPBinEascPinGS8tq3Yd8OVNeuzRTMWwvJ4oMheTgPvCbvjdT+i+Wg1KTTkGqP65q8HD900XN/3zgR8vWFYjcBM0w5ByAKPqfN+IvNP3ZpFbtzwSg5v/tD82DpFUPnzsv2l96AILAmTOl6VMAp/tEq2bKhjEJtOmXXnLTs4grsjRCEvAgVxJwwCfhugIM/hxZEXidN99fCfujaY8DlTRfAU15ilPo81K6r3EH7HdiolICoJTgDoPS"
    base64 .= "r3SrT5es2EjPGlgAUlSFAq4FugMLWQNUB9DUAyhoATgS4Fr+sfYn4Eu3nov6m+BfrPXjpJ+ABEx3IAJ/uZDA2j0pLFi0Eb5y3Bj8/0kQEC2As5AAno4h07JayZDO2bLabZnyWiIAIoHWvaHPWffRi7Z5D7K5JwBv3uEoMN3GgHbb8XOXgl0B718MDBb5dU8G7nghFgv6gABsEpE1/21/emD6h6Y1+dM6+Md0qX33T9dg95+AxAtqVK/p69IEe0zsfloPCYL3DWMS6DQkzRw+OH306XfpPmjC55GAjkgUba89BdZKQfCr+X/WFVN52K/PPhQXAJ9nGD2ji1/I8+szMlFpnoDpvcDjW/dPe426jwhA3QB1o/D/qhaAdccc+KMeAc0F0Pz/OAioA4FsN6DP/jPm//bmVM1/O/Jvn9H/AmIDf0oASgKrdqawcN1uOPz7F1NaMFcJwoQg7Aqsnx9DpkW1A8qHHJEprWliAsAXCQmgF9T8nSf9yJ/w0YsCONxuI8HhsfHxTuMb0BOpBBo/1jjqFigBaOqvj/qH1XALEIDR/mr+P/PSh2hOp0lnDpY5cNsgoGr2cgS2308AM1ZAcK5uO3xI+sWK2vTZFzmzkkmA7+8tAY1NeGGiCLX/hs274NCvS/cfaf86LviB1gan+kKG1w0JeP+fxy7oug4U4mSnpDMGLwekk5+2Mz55AmA3QFwx4w54EveKwGcDGvDvNqAPpgOTDECa1gs8AXC/fx4BqCUQA50EQR1s8y4A+f78mWIAcPlWtgKWbwc48jdXQ9JxCIOfSAAT44Z9lHT/y+di3LSYtn9l7dez5Zi5xgRAEeNWvWDMVVz6mwnAkwD+qDERxCTAP7zmhsfHFjrHugQ2b0AIQF42TwDiArgEIJkY0/n8vluNXQANAIYRdav9f3Tq9WnSureYw5L9R5pdg2oG8GTae/eAgK5WgSUPFxvA/cPSpP3g9MuV9enkZ94lDYtFfDQwiM9i4xLe5/ei"
    base64 .= "2n/MPx5n7S/mPVkaeH36dMQjdQD4WR2RsbkvQU4JBLrvIQrg0H7poccOh2WrNjMJNPtJX/D/rG6XirUC4t/Y5v8zAeS7AD73X0ULgIglgCSw07oAqv2l+y8mAAN8a/6r1ifwb8+ly7c1p8u2ohWQgzW7U/j2KTfQZLeuWjAnAy1LKmq+GuOmxbT9yqp/lMUMQCQBBD++AG16wsW3vsAEEACWQas/qt8WbtegDyeE8D7rCoTX8/s9EfgoM2sXq/k1+OdfRA7+5RNA7PuHBOCTfx54/PU0aduPK+Y4/11B5CPrqvUJUAI0RxRiFfC6Lgu4cB2loj7F0ur7dRiU3nA7jw9AiXsHHOhzHJ/A/ar933h/FfwL/kZY7Yd+L+9qKDlZF0Cf2T0DP5e4DpLo5NwbIQD8vm16w3f/cDXs3s05DL52gQ8IuqAg/TYSLFZFYcCv74JNAXZpwAEBsMlvRwA6Agiy/zTIl9/Pn08AbP6jtvcEkEPTP0XgIwEs25qDdQ0p/KjHLZAcNoAtAKwWTJWCh69Juo5pE+Om5bTymn9lAkCtJzGANr3gykmz6Ye3+d1onlvNbQHuCUDHgOt+Xo4JQIHuycGTgicA6WqS420vgGofDfwxAUjXnwN/GP13Q3+N6b9m/XbocMLZaXLoAKMJLVAkNdoSAIKLAOWBRevq81vw6zUVgHhux6Fp0qYfDBx9D5UdY5eAxyKgeJO/mdKT1UrZvacJvvbry1IEp+/2o3vo4CTIlGPlIhyIxPe1lgs/Mz4jugd0rvQa+LgA5QTQ+TVkCf6u763Q1MT3VzfAkQBZA5EVEBCAdwedJSDDgRH4Ggewef9EABoElBoAa4I6gD4JiMAtJr0Dvax7scBn8AsBkOZnEsjBhqYUft5nnBCABAExG7BL/YaktPaQGDYtpwkBZJEAaAz7UEja9oYrIgKIwY5BvuAHdiPBIitA95ErEGp9Ar90G1I3ohICmZNRmrGJ/jsCkC4/3+8fxgDs"
    base64 .= "wB8WTwCqfX/b95Y0+WpPH+03BOBB5V0ARwAEdAW1gD/Qsl77aj6BB+Qw1rgH9YCjf/x3ePEVHiuAgg0ThxD8zU2+zx99htPrbkuTg3qxW+FGHvr+f7JU0PfHYcgG4OR+OBLCdTrOB/+0h0O7D4XAMHkoObBH+vu+42BPAxOmulacHdhMv4EPDDJJ428XvAtGbDFQLgqiI/+EBAT8SgAEfrIAGPj6iWC3AcAA9IYEVtiIv1gBHvz8qQTwr/0sAVC5cEwH3ph0HnloDJsW0/Yrq/1lFsuAlVd7C4AIYJYjgHw29xFeD3LV+v4Tmd7v85ogNv2d/y8BR132cQAWHgSknxr8CxN/gmG0Ijb6j9IsGvX8a56UUX9s+itIPXjJlJaAmmpRQwTO51YCEM2PACTrILAmTIBQYwhcMGT/ToPh7MumwjaxBpAGmADY/EYZcv5DVJjUdzEyOfkkJLYEfADQxC3yiEmfQ6+lgDcWiz4vEVXv9Id/vCZdvW4b5QhghiIHBCXvgsjYTy1urTtVHjEJ+B6AAtWA3Mg/O/7fxABiE5+Segz4aTnU/EwAsQXQDMuQALblYGNzCj/vywRA9QGpSChaAMM3JZ2Gtdwpw/YrHfprdgGQAMQHbNML/nEbEwD+WPrDkWlngMxgV5Pff4a+ngG/IwgmEWdNFIgBOAKI04El/18Lj6ov6ot+aN4/p9E6zS+R/5xM7nHNhBdoxF9Sgt85AoKC25r0Yu47rW+Ca9a8V4uBNbLZjtrV9MNrQI60MY47OKgnVH73HLjv0VckQMiydcdu+OOAWwCtBTTPs6TBhYwoWKlugGwzmYA+IKifHPVXwvDP7wlAScDHQmR7q15pl+9ekL40/xN6PpxhRwmXMgSxbJj8Nvy7KdFb95CVg/P/AwJQ8OvoP80DyCeA2Ne3mh9dgNDk9xrfbcOovyWArUwA/4ouwKH9XTVsLBGebfEEUDL039ACyIoFQIGlNj3hSmsBWMDHYvp1Cfx5"
    base64 .= "qZ9+3QYHvUtRwBqQiHKeBWAIgCwAefl833/c7ccZdar9FVSX3fI8Z9BhyS8yhb12VC3N60azO5DHwPcAc8vODI+2k5/tu+M8yChlN03a9kyTVj3Tn59xc7rg3RXpa+8sh2N+fikkB53JJb+IWAygrcZ29/C9Fv470b3NgCHdL76/sWrEkvAEoYRQXpsmh/RPD+g0KP37NdOhERMSadCQWAPiCrCFpq6AJ3h+X/gd8BYAg99mAjIBaAVg9fuN6W8sAPb9www/l+WX5/dbQuDuv8ACyGEMYCzNgZFUcInwTBWNCNyYdB7Sgl2A0prfeALAbLIhkLTuAVdOjAnAmv5iyjkNbwHvCcFaATwZpBCAWgIBEaglYFKOCxGA5ABgDcG8lN94xJ9m0eUY+Nt37oH+o+6CpG1/M9pPtH0Q1bfA9+DPBkThwR2a+pG57bS+Xl/WXQKOFuXQqkK1adK2f/r5iqHpv1TVQXLYEMhUDJPhvJLoo8DVawlxeeB6ElMzn7+rTRlWje/zACwBcNxCl/k8EiyVdtCZ8K3fXA6z5n7sSBUnW8HyYWHPgM8OVBJg7R9KEAMoUPxDo/7Y7aeDe1Zubyro82N+PxOB+PsCdDX9vUXA+6wL8LPet9LcD342bIwBDNvYooOA+5VV/4KDgBIDQAJodSZcMXGmIwAFt/rycXdOrPX5HE3z1NFfheMF+mKoJWBdADcuwCT/aN9/ONrPR/2DLj+j9V+cvxiO/vFfIfnq6eQ3Z8vrgr59NK0VwHa7k8CPFsBQ0EyBZo+3QUTJxAssCwWWIQDSxGph1FCJLrJQsEITWRQS5HNddgbwYlX4aL4mLTH43bO4wKFup/v7EmHmWO8K4LNx9zDXFfDp4jhhSo/aifD2h6vd/5nmjRRrwPXiSGzHKwqT/ecIgCsBBynAUeKPNfkRyF7rN5kYABOA5vkrAQSi2t9YARsaU/hpr1vIBaDKQEQCWCCnrmX3AnAQsB7TgAMCuHzCDPpB"
    base64 .= "fRqn1/4W8JYg8knB9/VixNdbC4VdCbYClAS06y+0AAql/SoBKOibJMiH8smKjTD0vAdhvxIcmNOfB/lIog9FxxX4kZkfmvZhZJ/OZe0pGnmYAWB4nAOW+NnBPutzyz4mCh6UpRo7zEVQUU3vweyJwKb4WnLy8Q6v7U0MJMgd8M9FQ4nJOsRPuReSQCe2Br7QpQ76jLwP5r6+xP3ftYo0ZXC6oCBbfJYEYv+fCUBIQCb/cHn/psinmvrB0F43yk8JwAT8EOxKBoYASJAAmtQC8EHApAtaAHUtPAZQNuSX2Yphe7NCAEnZEPpRLx/PiUB+RpdCmt8vqzmnP+y+CMASR+AKGIsgIAA3JNhU/bHgN0U0cFZcfQHf/WgVDPvbw3BQtzoe4NMZtZd0v0XaMWu0OwKA1hUk1jVwwMdlicCjhuykCUReCpnh8bKCyZEHWwS+a4+6H8NuPt2vg3kckNWcd+6EIQA/OMj1IvheCmMRRN/VfRciNk4f5mdkF4YqIuE7gwOScLrtjgPgR3++Bh6e/gYNJMPfgXoGGowVELgC8RgAawFY878AAcSmvyGF0N8XU1/EWgKOACQISDEAtADQ5aI4AHUDbkmqhraPcdNiGroAmXIaCShBwIgA8vz5wkJ9uuLnB8e6XG9J/qBjmExCC4B7CkIrwCcDEQG4tF8b8eegnwL/ocdfh1+efi18rhzHNPRNkw5DuT/bFcQwL3YeGAuIA4Wa1wQa9qkpqWdg+oWudWnSCe/jta8nGqtN9d7+GRhMukzaVgBOmpnu4Z9DE3g0mKfnaLFPXBd3QtwTHNuQtOuvk4D4bkSJWzgLSMQ+Y+ji4DYmI/0+TIJaGQktgkFcTOXgfvDz026E9xdxcREkABsU9AQQmf9u5p/8nH/nAhQa1ksavzDwCxMABwFxfSmJEgD2AkhxUB8D2NzCLYDaX2bLxQXQH7NVD3IBkMVJ6+tgjtjcNwUdnaY3Wj8kDx/5jUmiUM+ABo90YBAF"
    base64 .= "/wrk/Sv4V6zdBr/qeSulsCate9LL6EEloLSgl6QX+/J/KimoCS9lwchPb9Ur/cnp16fPz1mYHlA+NE06Dnb30gE3gSltwa8uBz2LtQKkmCgB3R+DwOTzxSog90OA6AhA70vDgNOkw8D0c+WD0l/2HgtJBywbZnomlJDsc7jvqf8bEToGP5WYbBxB7qUEQ89WTd2a7Y4aBq+/t5JmGtKgriUAfSco+h/V/9NhwEH/P5GAGdXnhAt7aGygoMlPpn4+ARAJiAvw874TiADcWADMAygftqGF9wJIHoCLAfBowMsnzCQCIHMeu22c+S8i4Kcf0U3z5MmAf9xwPSAP8xkHBX13oGh/k/wTjvgjZx8WL9sIFd/9KySt+jF4SGQcvIJPQUbLXrsRsBwZuG4yLJCaRxBsCjNgkta90srvngsr13ANvaF/eThNDurHIC2RKbeMGe6ArusOaOrfexLAY3xQMhYtTa7fRa+Jz87FP0kb46QgX/oTnHX5w9DQCND1RxfyXAd6n+Camsos3zMgASUJTnDiYCQXjvWk6F0OLoqCE5LgpKOnwFE/+Sts29EIO5t5rEBoAWgcIAfrdtnkH8n7d1V/bPef5P9rtF8Cf6z5TeDPmvsu2Kf9/rJsCGC9JQAEvxQGzVYMa+FBQMoDQAIYYsYC9IYrJs4SAtAfymtu1u46lDOyADTyz+up35+v+d3yThsDUAugUA+AIQCslNsM1MX389OuguSLf5ZItZi5Yo57M1k+5aV2pKCakJat+a0g8yY6EQWa/W37QeVJF8Hi5Rud67Fxy6605NsXpMnB/dTfNuBUoMj9EUii5d1YfrIc9HgkAPy0gT8FpLoA8lzuO2j5b3Hjvno6/H7AWCx0Rs/35Mx3IGnXC3AcggN+geCmIwF6Tk9UHDNA0DMJZKV6tLoeHCNg4uMJSnmiEuxSvm/qa/QMNg5gU4J1JKDt90ewB4N/CPwc7XfgtxbAvvx/0fje32efn0RIAF0AJICf"
    base64 .= "SSIQmv9ZNxZg2Kaka0t2AZAA1AVwqcB9KBUYTTfnvzuJx3EbJncJHYYYXOkntRgU/NotJFaAcQHI9I9iAK4HwET+8aWaidN4tevBEWk3NZb3xTUaroBXM9qTgYhoNpcs43xsBZ5c46Ce6ZE/uQg+WbmF7q+jdTA97tmXPkgzh/VPkw5DGFzOsghdAQdiKSqqZjMn6ygIFfgKeDbvdQyAkpbTvPRd0epg8H/3D1fA9l2cWqwDny65+TlIWvWHpETcCuPje+CLqBUQuAfyPFI7kv9PYuXQc/jJRvmZMaehLww+/yG6Pw0tVytAfnd9b/Km/nJlv8LCH7H57wHvo/4Mfo7+L9vWnC7dysN+0d/PI4GtOSKADZQHwEFAzLugbsBKnCqvfnNSNaoFBwHJBfC9AJoKfNmEmUIAYt4r6FXr55n9dnLHkBg88BXwLM70N+Z/4AKIBaBjAGy9P3QB8KX6+/VP89x4avYGBGB8awt2MqPNciCiTZ3IgBrcfuCZKSbArF7HtfNxoA5PJ+JH7F2Nc/W17g1JZwSr1dIGZKT93XwCPjmnvBa4B4K1rO/+U0KSZ3Klv0Kio+9+4Gnwrd9eARu37KbncUOJ5fl6j7oXkq/0oKHPDFz/f3HkIyMJwwCkfhoCU3eJt7n4g7MEyoamaAH8bsCtdO+tDVorkMlfFQgqDNv/72v/i+Y3loAd4uu6/6i4Bw7vlSIfjgBIyyP4HQEg2NUNwGUVSgXuO156AXh6PAoCdsFegJZMAJQHYAmAzTaMATgCiAo4shjT3wAfP50LEFkLcTeiywlwowXjbkDvAuBMQNr/T0FAIYABY+6jvIUMmpxIAOR/SxReK98Y8DuTOkqddUNjCez0MktXnET4W/VOTx06yQ3fbc75cuJaqktJ4KzLpwCOosPuQQt8FgSdanELfvsMAnyJZTgLISj+qeDnAFzSeUiKmv8XZ14PW7bvoefgYc/oJmExUuojpfU/DRqfJl8+IyWScuD1"
    base64 .= "7hEtk8+v/6OYBFAk1kAEEAkRwNA0UzIkTQ46GU6tHkfPs4XqS/puX0cAMgow9v818YctAD8PYNAN6H1/IQGf5+/8fgd+IQCSsBfADQfGTEAlAM4DaOG9AKXVv7KZgGRCSiagJwCr+fkH8wQgZj+VdJZ9QhpKBkwgYurngd/mAthuQJsIpFYAZwJiyqkSwPALH2ONiy+eBN+c9lfgcyae0eoIoNDctUEwOY/G1mP+e7bjIFfUk7VqWKqLhddR1eIxY7BmX+t+aXI4/l99opB/BhFnVtt7G1dEQa/puM5tMFr48H6QHHQG9Bt9FzTK2H2uM4gDoICSozQ7kskrhYFj7uWhxR1wCnQFb0iWJG7YsAYD3f9Hvot1tfT/r0HQ6hSf68LrH2cCyMsF4HeIkoDc4J+o2y8e+CMmvyUABXvo95sgH8oWD3YvzbCEJAfrG1P4WS9JBUYCcHkAw1r4cOBgLIDPBLxs/AwmADXpRdyy0fDO97f7DVE4ayAIAnoCUO3v3QAbBMx3A5AAsAcAX6o7H30FkoMHsD9LFX1s9D0W1uy4TCZ9nnY2pIAz6x50JpR/5zx49qWPCPwIbi3myWW7sLioL+Wl1XyUKG6+ew58nvxgDgzy/W1mn0bTPSE5YGmSEWt5V+dfLQHnGrTpBV+qHAo33ekrDPG0Y2EdBLuOvyt+oWsmvJAegLGTg7kQKv1v3DRiah0EpBj/L9X14FoSOKDJEgD+Hu0HpDNeWUQTzKiFF/cCrNvFIwA1/Tc2920KsB3m65fZ3HcRf9vFlyce/EQARAwSBAzGAqgF8JnoBUACMIlARABsATifXsDsQa6mvwKfUzm9KxAeF/j+LvlHEoAKDA32eQCSBuy6An0MAIekLlq+Cb6EiTiHD+IXjkjAWwAMdPviKtDzCcBZA4cOSHHCzV4j7oT1m3aJ1ucyYoVAHxNAU44r+eB5895Ykp7wiwspfpAcPsgMFbYEoM+lnwJw/Q6OAMz6oX3pd/rh"
    base64 .= "n6+BtyQXH+sc8OhHTI7iWX1IqC4ClkhnAsBtDZI1OfvVxdDtpL+myYE9U8ro065gjaXkAV+fwWh+AvtgOc/HAJI2PdLjfvG3dEcjwLZGJACv/TWGhO+Ldv+t2dHkA3+B5rdRfxvxN6m+An4Eve/yM8BHoBsrQIN/SABLtuRgnSMA7AUIBgO1cAIQFwADNlntQmrVg1wAZG0O7OVreRWbwmnjAAEJiKugGt+TAZv9+yYAP6yUSUBdAD8JCL7EfUffnSZf7eFfUA2O5Wkw9qt1u9P2uB/79jsOIaBWfOdcePgJrorL5jQDn0xqV7bb1/LXKkN28k4ciYj+NhXQaGhKr5/wAlSe9Feagw9nDHK9Dhz9d8/IXYiq5b3vz92GtWnSflCKw7UrvjMGJtz7kqbcpnhPN9molELTEZI6NZrW9dMy30gSeO7m7XvS2vMfSJPD+1MxGE7x1f+lmvfm0/n5lgAw/oKCvr/GJE5Nb3/kVSoi4nIAnPuXH/yzA4CQBLjLr3Dk35r5/NlE4hJ+ooi/IwAEvLMEGPyfIAHgYCDTC4AWQBZ7AVo8AXTWkmChC4CZgJYAWLtb4OvgjVisJaCBHo0BiOmn6cBxHEADgdRdZLMBdTCQFgFlEsAiIGilLF+9DdodO4ojuORvU566dkX55BXnSzszl90B1HytesAXKqphzKWTYdNWjqBjUU5fr18m9ZSpxWylIWtq8zFAvjgSgIxPIBfinY/WUtCy7dGjZWyCWAPaU1EgTuD8f5TOQ+Gon1wEEx+Yp8Cn3wifTysf0yxIUheRa/jx/4nG7AeFU3wB1WZ5wBfmLoSv/+ISrjjcfrALEHqtrrMMyXuCJr+LuwyFjIIf/6cH9Up/cOo1KXZA7myC1JUJ065j8/6Q+Y/9/i7zT6v9xhV/ZKRfHsCtNAVJPj7iH5r8SAKfGAJY24AEwKnAqP25J4AIoIXXAygZ+nMcC4C9AFl1AVr3gEvHMwFoiSbN0/Zan7eFFgEf"
    base64 .= "S+AX4lDtzz+6xgT21SXIJqKbWkr6jYOUYKkFSC8xvfhsyj785Bs8u2tH94KKv6/gty+vmLmdBlPWY7ZTfzi9ZhK8/eEap/XtRB3Wh9apvL1pzeDT6cfoOHUHxMy+b+oC+NrP/w7tjh0Jbb42Bv6lWz1pdB9Esxl9pHUF/JzYRCPvxBIo/c658G89roP7pi0Q6wTEvA+nFt/ZkEsZ9Fo1CXtRuCeF/neGCNil4mfFIirXTZwJ7Y8fw7US1bUqRRN/CGSwMIlaipx4hPGSlMCvA5EO7pe2PXIkfLRkA71DYQagN/0Z/Fz006b7xuW+4/5+6+vbYJ+a/QEBCAm4gJ+4AUoAn2xB4arATABYEUgGA6FljKMBW3YQsPpXbjCQ/rCte1AeAPrYDHxha1uyWQdvFDD5rTvg8wVMbkBgAYhroD0B4id6l8DXCQiCgWIJ0MsuL+/Nd8+F5LCBkLTrLcEs0vBiSgvwcbnjYArwZQ7vS1Vv5y1Y6oHfrGCXz0YuLcaAZ82vZjQv+wlIwxqE/ExvvLsCMh36Q9LqDJ5zsDPnKlAmHVsozm3JOj/fuwCs/dViwWcfSBWb8Plx4BPeQ5+NBkc5YEu3qRAA/898wQ7ah0VVDBHg9j2SObh6/Y703MumpF+trMHuxTRpjwlECH4lAI0VDEH/H7v8OG7Rthd8qaQ/PDeHJ0Ah8JvKQDonoL4f+QN/bOBP+/wtARjwxwRgND2v+/5+9vWNCBk4AsBeAHIBZCyA1APIlg9r4aMBsRfAZQJKOikOBpo0yxCA1/o8YYO3AJgAQuD7bRrsiUggjwBk2RGAmIsxCXxKXQCcvAJfuAefeB0OPaoWkq/2gOSwwQw4jHSj743+baszoc3RI6HvyLth3gI/fh01qfrPquld8CzPn85fdpYBEQBei5/nqnHPQ3KgTDdOWlNdD+/7e+3vBimJhWBcF7UIUDBJ6MAz4Q/9xzoCYHPfa3cFugr9z+j/BlRNibabyVWZLIQk"
    base64 .= "GsH1FHz0yXoY9reHoPWRw7g0GbpZnQcBBf00b6RkECSH94Hkq6fB4ceNgBfmMfi5FkCB7D9jLTorwHT9xdV+GficBrxiX+CXgJ+SwDIX8POmfyhNLgCI3YBMALdyVWCXB4C1Mj8LBIC9AJK+SYGcVmfClbexBYBZWYHmdz+c9+GsC+DdAL9uU4PZBAwDgXFA0PUSGGuA04P5U0cG6kurvQJoeuOLt3T1Fjj/H0/Asb+4AlodOQy+0q0GSr93Afy2/3i45c5ZsHQVp/Gyxg8rCXlQm4AZlbtiYAVAE01L99fjyR3ACDwTwNmYD3BgL+nC84NmKPag2t8t2/Rc3SckYKwAIul2/eBHJ19D98D76fNQopSAW6dPcxLM6qs1FrTOAhfwYALQhCsebEX/01Vb4JIbnoIjf/w3SA7vC8lBf4ak1ek8+rJtL/hKlwHQb8Tt9L8n8AvpaEIXunUU/XdBZf8eBd1/SgBa999k/ZH578Avqb4C9kIWgEb888BvtpEFYAngEAwCovlfKwRQtznp2KIJQEcDciCHewHOgMsmzGACwHnanBXAPxgytv0BHQnssNsjAggyB7074GIAkQsQuAEYQJKXSV9c1lxq5opGbuIXV7QXBeKWrNgEHy/dAFu2NzjQ40utXWQ2au7NewSTzoen5cbBaVY2q2WbIQNvGbAQAVyOBIBTjtWmSYlG+W3ATwjAxgFcd5+4A65rTmICKIcMhB/++Wr6LugCEfj3ofkLAT6os+CIgknAVlum6zVSoJC+D7oNOI/BDROfhdGXPgznXfU43PXIK/DxUh4Yhe+MvS+DP4oB6PsjioVSf029v6DvP8r5d9H/Qr6+tQD2qf05AEifjgSEAIJEICaAbPmw9UnZiHYxblpMQwKgYIcQAKXUtjoDLh3/AjQSAQigZc52Tde0c7hba8DHDHxcwPn+Km67dQFkKmlDBBoI1KQgzQxUk9VPDRaCUMGNCiyIlouZ73x659uL5nbg9fUG"
    base64 .= "nWYV4OP8A87yCAJpURDOEcA0HiasFkCJfGrmnSUEBb2kMcsIOx+0FP+bfG0igKvoexEBWMDK/0Y1vy+tzhWW3HZHAAx+7yZ48UTA5LBbCqzGgqSLFoOep+DX+o7aA0AugCsDJgRAvQC+799lAUaj/jwB+JF8MfCXbmmirj7dFmt/ZxHoPlqXbkAkgHZ9GfwVOEtw/d5sRf3apKLm4Bg3Lab5PADtymECwExASwBap82LBz9P4aRs7n9YZXnnDpgZYEOXwMcBAu2vPQBi+rteACsWqA3av22Ddb6bLgQ9R+5Dnz4EvwOzFCFxRKOkYwggLlKqg5XIAjior0uckWw+AbnmLCgR+OQaXhaf3/Zc6Ge7vvCDP11JwEN3Y1/aPxSr9a1l4F0ENd3t/9kGD3WdvrOWAqfvzdvovoGrAfSpMQDNA9EcAH63pPuvQPAv7AHwJMDDeX1ev/P3xffnRJ98AiDAiyzdmkuXbGlOqRsQCaDPeEMA0g1YXt/SLYDBv3GDgZwFwHkA7AL4H8mP1vIEQPtx3RLAPnoHXHzAWgOiEbTqkB8bEHYDxuD3SUGhKMAD8Ms897TdTG3Fmh/Tii0BhMLlrmUAkgN7/n0D8GPPgQQlx1z2KCRfPdOlyHqQ264/TsP1ef8MdBbsVxcysATQthf84E+X0z325LgSb0wAlghQs6uWF4CmClD9v25rwGVe9/9riQ3Y62MPAwGe4wU0PZghA0sAuI0IYI+Av1BXYDQAiF0BX/nnnxFAAH4T/LORfk8ASgK0nH6iBEDdgDwvAOWNVGBRUJoXoIVbACVDfosEQAVBSOP4RCANAoaan8FPnzqJg1s2BGB6DvbVZWhJwMUCTCDQmf8FCYA/MfqvPv//RPnr1VMg+fLJlCGnAUCXYONcAGPqm6i/ZAB6t8BlBQ6BpM2Z8NNTr8i73/8j0RZvLygNUgvA/bauJ8ArDV8IRGMB3vz34PcTegT5/ibLT3P9EeTcxef9fEsCuo6f"
    base64 .= "n2wFsgB+3OMmjgHIxC6ZLiP2ZsuHr07aD225swMjAWTK6zwBUB5AT0oEIhfAjNIKwR8Rg7J51Ftgj3FxAiUAiQ9w3UEfD/AWgIA/0kqodawvunbDdnj347Xwxvsr4LW3l8L8t5bC/LeXwctvfAJzFyyCuQsWw7wFi2HOayiLSF6avwhefPVjmP3KQpj18kKY+fJHMGPuR/Dcix/AM7Pfg+defB+epeUP6BPl6dnvw1Mz34UnZ7wLT7zwDkx//m14YgavT38B5R35fBemPfcOPDXrfTh56ETqt6dEGVPJ1wUBSZgAuL8ffwPqAnT7XM8Brcsw3PaD0q4//ns68f65MP7eOXDrPS+lN90xK73x9plww20zSK6bNAOunTgDrpk4A65GmTADrpkwA64a/wJcccszcNlNT8OlNz4NF9/4JFx8wxNwyQ1PwkXXPwkXXvcECy5f/yT87bon4YJrpsMFV0+H86+anp531fT0nCumpmMunwyjL58Coy6bDCMvnQwjLpkMwy96BIZf9CiMuHgynHfVdBh310yY9+ZSF0TE35PjAD4WpO8X9wRIIDAAfzShh0kDdtrfEUEY9WcCYDLgbQj4cLtaAD/pcbNYAOoCYAxg2IYW7gLU/AYJIFs2hDIBybxs3QsuEQJQZmbgF4oFKAEw6C0RhOdEgUJjARQmANP3r74pzQnIvjWm2066fx786M9XwyHHj4bPdR0BB1TWwf4VNbBfeTXsVz4UsmWDIVMyEDKlKIOkZgBmtGG5KlweBEnngSKDqKw1Da3FxB1cxsQdFCz22XFQSttxP0p7nBijr6zj9v5AyTK0PJCXD+1NiTvUvUoFMkSbE5ilxqC4Az7jjwjA9BDEcQHZh2MXMKDYtifX+sOJOtr2SakqrxXch/kPbWk/z4eIgvtayzFYRLUVSg9eJtF9ur8X72/VK01a98GaiLIux+KQ7NZ9UFIaBo3rmPx00Mmwf8lA+F2fcenbH60hs2HDLiwVx+Xi"
    base64 .= "1AqwBODG/W9r2gcB6LTeCv78rr7A7HcJP/sSjgFQN2AQA0AC+CzUA6BUYKkJKBYAdgNaAnAkIIwdWAMS+Q+0vQLfWQHaa+BjAj4QqL0Axg2g2gC+MKhqfgT/mx+ugm/+8hJI2vTFoaw8XRVO9VWCeQwoWh0IPzmNlkSX6dP52JHYoqI0Ik6q7wT7zbpU9dF9WuhDn0Gew/frx6MTtRdA3AAeLixEoTkAPoeAexA4bsD3dCm5pnKQzN4jg4l0OyUQkXlbR584MakblVhIpOdBhbMAsbqwdVXEaqFl+72kPBk9Qw0kbQakB1ZWp1Oee4tMgU27cykHA6M4wD5SgBH4tuwXuwDi/5vofgzuPBLYbMQdY7oBhQCyOBioyzAkgBY+FgAHA5ELYMqCt+4Bl4ybAXvyCKCQeIDrjxjsj1wC1yMQBAOjZKCYAGRyCQT/wiUb4LBj6iH56qnyUsuU2HlZc1q73xey9ELHS+kvqgDMNe5kv2wXgLjKQeblNvXx6B4CJgMoBqUAhv6vqvkL1yqQuIABpAFmXu+AjwnQPdRycPeVqbzcWAK5jvtf+OnGuDaB+5/J/5KexVX9UeBzjELBTse6OQfz/z/++7AMTZODz4QDu9bAx0s2ppgnhb+3HRGI4noCAvDbIb9hSW8d6YeZfQH4A4Dz+mLZRp9m/yebm9MgD4BcAOwGHCZ5AINasAtQUvMzGQuAIhZAD7h4rCEAqdCqP5IlBF4OqrmmeSThXINQkAR8V6Bqf+0G5DwAzf/HstK7GprhW3+4BpJWPGRVtZwHnR837/rZ6WUsVM1GjyNtZcAv18LZcIOhxOZabhhx/hTcSkTewtAuPPXlrU+v4LTkpcDh78NWgcYJvBvgrQEZJkzb9V7GwrH5BvpdAiK0JKTfQask8zX5WjoU2B8jxOie21s2/n+h1YKzRFT4bvWFXqMeIFdAZwnG94ALgshIQBcDMBrfEIADvw7ysf59ZAEsVmIwBBAsk6gLICXB"
    base64 .= "9P9DBFC3voX3AuBowCgTsPWZNBgIo7cE8O0W/N4i8CIkIcM5PVkYF8FYASzeDfDJQLYbUKP/OA04d6mNvXs2JF/+s2g7efHomY2m1CCbebHtS8v7Uevb/aFZriZ2CH7ZRnXywnPCF59N+bCwBnf/WWGA6XMr+FVEaxKY1dXAdXu+SHB/3CcmuiMCtSDs97LfSYKLzhVR8jSEIyTCbon+X3RG5ZgAzP8tILxqIh4cm/HlbrXw/icb0525lErCayDQVv/VJCAb/XfAl0QfivhHZj6b+t4aQKCjLJJPlhx8gmIJoMETQILaX1OBy1r65KDlph6AmqytzoDLJyoBFAK8EbEOrJWA58TBwrBr0PQEUDTYJwP5IcG+/39HE0AzpHDSv19J5EQmr9Gy7mWPNVRQaedTxB3Hg3F4Uo74uJgQeNll8Ol2p7U1g88WzvBmMp9n/HO1YDQOoMtCAmpFhFaAPosHrPPJneamAUjB8c7yUQLRffa6DvwW2Nak13kDlLCi/xdbJ+F3pu+F8wieDg9O47kCNChM742WAo9GAXL+f1TI0w3mCYN84ToC3QJfJLAQUMQC8EVBUw4EIgHUtvTpwXV2YOwGRO2BY+TPhEvHzyICQCB7EoiWsc/WWAFe61vSkO2i9UMCkBiAqSTsXQAZ+NOQgwZIYdGKzXDgkaNoKK8zdc1sRl4LCTBRAtNflwXwFvQRqHFYrq7zsj/GmdH0kvvjrAsQBN4UVAI09t1N9D/Q/B78gXVgiQ4j/67ysdGwJHiOuEXqs/NcCQLEiIDcefo9jIURANp/t/BZ/f/R/1/kXPddNd+Bn4kIqU0PuHzsM0wAohRYccQjAaX8V1znL9b4gTlv3QHR8ptzBvxMCkoQuL5oSy5d05imP++rBDBMCABd49oWHgMorZXBQEIA0gtw6YRZeUFANfN1xBaKrntyyMFa5w7odrUCPAn4hCAbCPTpwM4CaOB8/hfmfMjR/hJ6+fzLKyBht8C+rKHv"
    base64 .= "zxNd8AvLs+7oC2sArQQRXCc6JgCFIYEgs68AiCwAnTmuohNpWBKQ7+aIxJrz3hJwElxDLQ8s1cWFOvT+DMZQw7vnkXWqS+ByFsx35cCeWC5scel+64agZEn7+3vx80uvQNveMOzCR7jilGaSxgSgAUAz+s8m/RTS/takD0BfSETzL9qC7kEuXYsEgLMDUwygLs0qAZTXrmvZMQCqB6DdgOICtPEEUAjsdj0gAFoPew28JaCxgLAr0HcH+joBjgCIBNj/f/SJBdyvjmMVrFkrL6RqJD+jjX7KC1zArA9BqNsscPPP4WPk2s6k9oDUZ2INK+e4T6ttC4mCVwuCWvCzC6Ba3/roXAzVmv0ctFNLwRGGmuSONPKfJ3hu+f76f3KfprvSnSf/h/j5nJUjVhr2liABDD3/fqk45XsBPAGI/781JAEd44+gtySQTwA+0Jcnzuy3YvMA+njSxRT58mEtPBW4bMgvmQBsRaCecMn4mQEBcI42B2oI5BEZUAqnWgmR1eBiAS4QaNwAM6OQLxfGKaM6CAgJ4L7HsPx3L0gwsYdIwL9geUB2Zn+8TrPuyAurWtG+/AU0twFCwW3GpHfnB8SgWhC34bqQVRSEzAciH6umvxKABTB9IsiJAGw3HYFNr2EAryRkLYHw3gpq/k7mf0vHFfr/KAlHz67baNkQAH6nNmdSBiFadjyq1FoAOAbAEoCO+zeJP//EAsgDPQUBmyIiQPNfP3OwFqsC97qZ3zH5H2Yr6vZmW7wFIASgVYHVArhk/CzYHVkArPXF1FfQmwEcbAmE7kAeCWgg0BQaiS0BdgP8vABMAC9D0uY0yeTDl92DIAaPNd+9Wa7bZE69yEwPSERA4TSkAjq4hwe/W5bj7TZ3fQEQg4B6McJryLP4c9mK4O/IxMx+tCcBJQDW9JqwI/EQIQONQ3ht77+TavuY+KzGD76Lnh8cFxGCu44Sgz4rf2e610F/hhtuf4F+V3UB+D3xg4BC81/7+8N6"
    base64 .= "/gUJwID80wjBE4BYAE0p/LTnjUQA3gJAAqhr4UFAWxKMXiAeDVjIBSgkq7ZJLXchAA4KRnEDA35vDUh3oKsdoLEAnxCkIwFxsM8TM9+FpN2ZgBV8GUSi3QpocpZCZj9HsAOQGSDqp9eU8qLrcgEQBKJgcsv+ul6jSmCPvoM915KNgFsBrgFAOcYTnwGXihYQdQk7LtdA/k8Fnt1+Twli2vtYorVkoWZ/3vUc6FU0CCnnH9IDnnzxQxpshhYgBY3d+2TG/pvgn6b8Ou2/2YDf9O/bgKDT8DH4iQDM5xaANY0p/IQsAJxlSvJCyAWo29SyU4F1YhAKrGHqqhQEmTCTLABn+hs/PyYBHcEVBgSt75/fLcjC26wlYOMAOiJwRy6FhSu2QKsj6iHpiIEkrK7DQS5+oTHoxC9f1mbo2S4reimdj+21roJCASeg031umwOA1XKeFKw/7QlDzjH3ZzAzgcVA9uCSAB6thwTgZj4KnkssN8kKdLEERzaSGSj3ds8fEJoSRexy2CHMfH/3bEQC4fPb76OBSP//rU6TQwelVT++CNbvaITNDSA5APy+EAFoCrADf77pX9jkb/La3xKAbHN5AJYYKADYjL0ARAA/7XULxQBcVicHAVs4AVBNwBFEAFks/YzdgGQBaAxANLsDNwNch2wq+O1xzg0wZJBHAOQWFCIAzgi0vQGb9nBPwMlD7wCqrkMvFFos+IJ5zcPg14CgipKA5g1oVVs9NwaTgswLg8X60BwAKxRECwnAWwUKSJ+ia+8ngBEy4xwA7/Nb89+Tggcji+brGwKQZQd+RwRsEfBzMfiZLOTZ6BjtRhTAu65Hs4/+B3qu/w7hc+E6/g+q06TjgDQ58HS47ZEF7P+b4J8jALUAKNMvHOOvpbzibr9YuwcWgAO/7QrkdQT+IvlEAtDBQDxeggYEfRYIQCYHpRiA9AJgWfCJGgPwgzNUu2O6b7yd9tleAZU8jZ9PBHEsgN0BzQvggCAmAr39"
    base64 .= "0Vr4UgVOX36GvOw6zbd5iU2GIIPGi9ekKl4TMgjxRcdJRqMIuvHh2Tw2JnVwD8rWE/dEzX4lJXE/HGD0mUQo888TkFn2VgN2gQpxWcJiLWu+4z7uUWjZHSMBuoAMFOw0sEl7GpRAhZTc/5u+f0CI+j+l79FhUJp88eT09PpJNMgMST3u/1cCcNl/puyXHfMfWAEK+ogEyAoQ0C/axAFAmw2I3X9EAmoBYAyACoJwNyBbAHV7sxW1m5LuLXhegAQTgSgIaIYDt+kJl02c7VwA3wMQWgMhCZh9NgAYuAKFLQEmgLB6kE4wiu7A5l2cFoxBo4effRtadauG5Ku9IDmsvwzd7c+lv3GiD5zlp9MgL1hHX4f22iG+eB59DkRJaRlLh7thvQNS2n44iRwnx9hj82QAn++GBpvtbtgwDic2cphdl3NJ4n1G6Dp4L31mMyx5n2K/3z6e0f1/9Hnxun390Ge73/0P5XegZRw2PZgB335AmrTtnSZfOTU9oPOg9KzLpqU7mlPY2MDgZwuA3xV9l1z6b4HkHwa/jPoLB/PkWQFONomZb8SSAK07FwAtgH7cVUmDwygI2LJTgZPyIf9KXxRn0lF2N4lAfnhmDlbjXG2WAIwroHXciAhsL8A+LAEbH7C5AUgGOtV4HA/AwSMYEPxw2Raov2gqHPGjC+DAbkPhgC7V8LnKGvh8VS38S1UtfKFrHXyxWz18+Yjh8OXuw+DL3ergy93r4CtHDIOvHlkPBx41HFodjVIPrY4eBq2PqYc2x9ZD2+OGw8HHjYCDjx8B7b42EtqdMBoOOfEsOPTE0XDYiWfBYSeOhvbfOIvk8G+NgQ7fPps/vzUGOn3nHOgo0vm750Ln754DnWW59PvnQflJ55OUfv9cKP3eOVD6vbOh7HvnQvlJ50L591kqTjoPKn7Ax+G+su+jnAfl3z+Pz/n+ObRedhKu43Xw2udD2ffPh5Lvnwcl38XrnkOfeP9OKPgM38HPs6EjPue3"
    base64 .= "z2b5jnyKdPz2GNrfkfadw9u+eRZ0+MYoOPzEEXD4iSOhwzfPgo7fwuucAx3wf3DCCDj8hOHQ4esjoeM3R0OHb4yGDiei4Hlj0sofXJD+4OSr4KxLH4W576zCYcCwuQGzS+27YKP/fuJPrfpjg4Au6m+CfWoNOFDTJ2t2SwQxCbDmx0/uBqQgYE8cDdiXxwK4IGCLnxtwyL9myvxwYJ4XgPMA2ALwo7PU18dlr/W9FUDb6TiNAUhwMM8C0LiAX2ciiOMBUUBQBFOUqbrMrmb4eMUWeG/ROnh3Mct7i9fDB5+shw+XboCFyzfBx8s3wcJl/Ll4xWZYvHILfLJqKyxdvRWWrtkKy1ZvhWX4uXYbLF+3HVas2w4r1++AlRtYVm3cCatJdsGajbtg7eZdsG7Lbidr5XP91j1ONmxrINmosr0BNqHsaIRNO8L1zTsbYbP9pGNYNu7Qcxph4/ZG2LC9QaSRrkvLO2T7tgZYL/fFT5R1W1nWb9sD67bugbVbUHbTMoo+L61vQcHvwst43JrN+H3xcyes2bQL1mzezeubdtP/BP9PK+h/tRNWbdwFqzbsghXrd5Is37AL1m9vJHMff6td2udvNL81/1nzm9TfqOpv0O2nBGAkJAA0+wsAXmVTM3zs1jkGsLoBS4JhEFBqArogIM4N2IJdABwNmEUCoKAa+ns8bdbF42YELoACOwZ7QTHkoK6BdwW82aczwngC8O4Bk4AkBxERmKCgjBbc3sT15rA7yQpmmKmgxYCC2keXreh2e7w9H6XQ9fGzEVJ6wd0yhMu0T5chhYac2YfrwAU98ZMkJ+uyDZfjdSyFFm8rJO44e569prm/E1wHPtaJPpvs25VLYWezESxI2pzCjqYUtjen9JugbGtKYUtjCht3QzDBLP3WUgHImf3R1F95PQDS7afmvv1U4Mepv0QAeSTQBB8j+GU7ksDHZC0IAZx5MwcBMQ2YgoBoAdRuatkFQcgFqBcC4JJZyUFnUD2A"
    base64 .= "gAAK+f7bmiLgi3UgZKHiewM84GlZxoAzKUgVIc0WJDdAioaYoCCK1grgkuFcOMSWttaiobiOlWxp1h43fRZXssVPXrfVfG2FXz/ph876U/jY/DkE8o4zJcP1evhJpbzNhB5aZttO5KmVeOOqv/ZcnR+BxU+aojX+8RgtDe6PC0Wvw/83mSzE3ZufBde5xj/GZZiMqfqv1G/Quv/6O2mdBwW/IwCn+SO/X62AaOSfDfrxMoPdWwB+4I/r2tMAn4gCn0Gv6zlHAqv2oAtwC7sArheAugFbeiIQlgQbzvUAEPyOAF4gs81p+5gAdO52EXcMLcfBQiEC8fecNRAQhLgEYh66SUfMJCOFugjpZYyqBmsBUV5H8LNm1iKiRfmPC1pKaG1ta0yDodpEwgXm/vMTgPqq0M7nl7H/Ludf/f6o2k888Acr9zif37kCSAb5yT6x2e9BHy/niAiYALQikHQdU3C8pY8GxESg8vq92cAFOIOKgiIBBOAWsXEBIgAiBCYF8vlNj4A9zwUEtbvQBgkDNyEMErF1oMFBTwJ5IwfNJBi4rP4nmtvo57/1/ipY8PZyeO2tZTDv9U/gpdcWw4vzF8PsVxfBzJc/hpnzFsKMeQvh+TkfSkVgrAL8HsnTs3gZqwBPf54rAj/+/Dsw7bm3Yeqzb8OUZ/kTZfIzb8IjT74BD09fAA8+/ho88PgCeHD66/DQ9Nfhwcdfh3unvgZ3T54Pd01+Fe4kmU+fd02ZD/dMWwB3TnkN7qBt8+H2R1+F2x55FW5/dD7c/th8uO3R+TDx4Vdh/IMvw/gH5sGEB1+GSY+8Sttvf/Q1d8ykR17hbY+9BpMe5vPvnMz7b3/kVbjjMbzHa7TtnqkL6JnunTof7ps6H+6ftoCe9dGn3oCpz75FlZBfmr8Y3vt4Lazb1uhIAS0DIgEBPw/tDkt+W/Db35feDVf0A7W+ifpjwQ/T/28sgTSv6k/k2xcCv7MA5HOhgl8IwLkAWBUYewG0"
    base64 .= "a7O8dm+mtKaFjwXAqcHKhu3NuF4ATgTCGIAjAAt6A34rWL5JCYB6B0xml7MCxOzjdd9L4NKHLREYYlD3QFOGwyHESgBAounD+IKu3rgDLrn+SfjOv10GBx87Cg6oqIP9y6phf+zuxMEzSHbUXYhdiAMg6YTdidJdqOK6t0zXmHbRueWBKZbppi457JpEObQPJIf0ZsHsskP7saCJeUgf3kbSN/rUZSx4ao7DZTwXX1CqAMyTckpF4DRp1y915wXXknNxG51v7637UPA5RfD58Plx9CUKVkDu2B++WFkDXX/wV+g3+n6Y/SrPrIyxA6rt534bXtaeHTL5ze/K70HU7ac5/17zp0u3NKVKAKYHgGby8S4BJwXFYI81v8YCPt7U5MHvYgC4T2MAN7lUYBnuvDdTVtPSXYDBv6FeACQAyQBjApgZEUAkxN6i+Y1LwNZCjmZ3VQLw4i0D9zLEFoJxD3TdEkBIAvk1BJAA8MWcPuN9KPnm+Tw1N77gHdC9qU6TztVp0mloylWEh/D04SiU7BJVEdYKv1x3T8QW/KBtUoJMy3y7BCDKmvPXk+u4a5t7mAQdPt5l/EXPYc6Lh/5KyrE7jrMdzadcUzIY3TFYRVmzC3XeQnt9qmyM+RVYQn0wJIcPgqQtkmE1DDr7AdiO8ZcmLuyhQVsmAI314O/oh4rbXiN8f7S7z0b8pdAnEwACX6fz2iJTebluQEn0Ccz+Jvh4c5MhAY4FxC6AIwdPACnlAehYAE8ALXx24M5Df89Vgc3EIDIYCIOA6uN7V4DBztuEBCKXwB0XE4AhEwU9Ww0hCShB2AChugFqVlJMQKcVMy4Bgn/qC+/DfodKPXwBj88a1HRezXSTtFmXQy8gM1WCuYKuZIdpzjxvLzxU2KTFen/SZNm5vPv43vJMbt2Dla9j0nkDkXRlyojUT58dycThtul+yeAT8NusQiIKyi50acbmmbh4KhLVl06F3/S+DrY0IPGC+P9hxF9/Q/sb"
    base64 .= "q8UYa34b+HOiMQDrAkQ9AIHW39QURP89yP16uA0DgTlYpVODoUWkvw3Nl1HbwucFKKv+AwU7rAWAZcEnzGILwEzRFMhWv52TOOSH1WXR+Dy/O4u1ErwrEInmERhrQCPHlgR8yjAL+qBYOXjl+u1w2Alj2DSmXg10a0RLu8E8fgxAABi/7gcRlWPxSymASQVBzb6gFJa9torZL4Qgw5B9WrBPv5VnsNv0OvJcVMrMkwa/qHQtMzRXv4N+D9bmDrx2v/0/GAJwYyAskTnCqoYsVRMeCknnAZB84Q9w3e0ziXiRgBn8Osbf9/zw7xtG/QPga6FP4/vzFF8mCBgk/ZjAXwT4GPS0PfD7Of2Xt+dg4aYcrNyTwo+xFwALgrgy8qgYW3ovQEAAEgOQgiCeAELBoA0SgJ++WZODjDUgyzrBI4ks67Gs6X2ugLMCjOZwVsB27SrULiWeYdZZALtZ++MUVqiZ1MTV/HQ2kbl0lQ7DdculplaAEwW9EoCIbHeVhwKx4Pfj6kPA2VF4Og4hOiYgERR7jxCMjowceYX3Zu2vZBFft9BoPh3AE4+FwE9jdejI0XZ94IifXkSugOb3h4k+/ve1VmI43Nd0+8kkH1bz83RfWt8vTPzJswDi7r+IGAIXQAhh4eYcrMSpwYgAZGowIgDERV0Lnx24c/XvuBfAlARr1YPKgqMLQGCXH0yBbJctMSj4namnJBBZD6ErEIHfmP9+3b9QQa+ACQhu2sPzzh33r3/nqi48Wo0m9lBAOXfAkYCC1gPMkwODPxsTQEHg43l6H0sGvlYe1yGUa0dEEBBAIHKdQsd5rS7XjLU/isYNPBHq9YKhvLQttgSM0HX5fkQmOmhMYgiZzjUwa8Ey2AlS5FOj/ub3ZcvPKw3b9bdMC30UGPATZAAKAfyzLj+SuLtvk08Csj0ARABiAfzETQyimYBUFryFWwA0O7AmAnkCuHSidwFslpbV5JYEGOih9leQ5xFAEA/wvQKuW9B0"
    base64 .= "FTEJaO6AxgTEGjCR5+25FN5evBG+0HUYDwDCkWtG64mJbCoHqzUgZroA24NMgGw0P1kQ+yCAUOR+7lhzPSEA3O/Kj+tcAzQZiZwrZMLL+Fw+0OcAa4EvAT5LABjMcyMEZRShIxM6J7Y25JpyfTd0WOIlTKqi/WWZAoZte8Okh1/myWR1iK8tG2d+c7Ug43TfEPxmmi/N/ItcgDzAR5rerUu338KNSAD5JED7LAG0swSApfJa+tRgJTW/pYpApTIcGM06nBx04mzYSUFAnZ2Fu2tY2zOQ2TrgddcbEJn+1ucLLQdPFNYKsEC3wSPbI8DppPyiaSwAE32efhErB6Pfj1Nxa4DPgtmD34q3BkQUfAL+bHn9P7cAAtCH19NeAl+bMNzn1s0+BrqJWyhgDcAdATgyUILwVg9rcf5feLKIgW9FXAG1HDT459wpLxIroDLfV014Vop8MkFbAnfgl8i/n9/PTvDpAn2Bv2/M/vQT7AEoRAAu+y/W+ghu7vqj7r+8fej/syWwinoBTBDQxgBaNgEM/TdOBR7iCaAVBwGRAPTHyrMCDPhtkC/cZ3sMQvKwpLHa5RBYjZ8fPdbuQR03wPEAThfGTLU7H8XCoT19tSBHALYwKBOBBeE+AUv+vvj9ov3ZAmBrQLdbADsA7uva8b0LkILfp8dGIFUNru4EAVK0tixzl5+6DtR16Ex/d158XbmXxAJcnIEJAfdrN6GShHQn4vDxm5+SIh/+d/Kmv1cCVqEEI/0c+M0cf1LlxxEAk0Be1x+C2ZEBgTsnn6rhCxMA7SfSyKWrG6kbME0O7uvcnUxZ7WeDAKgegCQCcUmwM+Hi8TNghxKAlGeONXlMCqTRI5AXFLIkJINQhhvz+d5n9GKtA84yZPM/7BHAQTw0dVir01wAy7+sEQjj9QB0EuRz4Fat792AgudZoBNRxPeIgW/Ig0hgXxaG0er2XmIVOAtAQeq0s/ffyTpxxxUGvYojFA0y0rK5pwgTjBJA"
    base64 .= "D7j05qfIArCa31kAwe/vzX+0APLMfgP6xZtkGffrNu0FMFo/f9APZ/cxyMXsp+4+Jgde9wShBPCTnrcQAXAVKNcN2MJjAOU1HAOQiUGIBA46Ey4aJwQg+dke9N6EU7dAl9XEI1GQmx9el5U0CrkLSgguRmCtgG22W1CmKpeoM758dz/2KidyWPPXASAfWA5ggemNn1azSw4Agd9bAyxiGZjr+viCvY8HsHcT7Dmf5prIuQVnMjKgdwD2MQEFvHQ9FgD/p4vX/HIvY2UEFkDrM+CyW54iNyy23MIYkJj+VvtLl58SAJNAfqBPB/y4mn6BxhcxJFBI27O1wP3+uB+1PxMAsAvQE4uC4rwA+j9FF6CmhZcEK6+ToqA2CHgmXDh2JmxPUzdAg0nAWwP0SftiF4FHc9n1gADMvkLkEHYVKkn4QJIWG9FYgLoAOFDlhZcXQdIJTVbVhNKV5V5iAY8AIZwD0JviIaB1nwF/ZEG4c2OTnWIO2lWn2+NrKzlFz6j7gm16ruwXK8Bpdqv5VYgkDEG4Zyv03cP7F3QTHLkaS6D1GXD1+GccAbDVJpadUwqe+H3wz0f/LfjVzMf+fQa/IYNgxF8EbtX6uj3e78iAfX8nkgj0ExwLcHBv6zbuzWImYIsmAJoaLCaAHkQA25AAhLXxByMSIPPNZnEJAeiyWVcJtL/Zzvv2LUwAZl222RiBugCbG1NYuHoHtD1+NJW2yuCUWNHMOF4jRi+zBQIBXAEaA8+sUzKMSwqCrAUOfWoGnvrRZE4HpcCZqArcX/Y5giAhIFPqsYDa++by3cK+e80YjPr/7fcPnjckHj02b5tul+AkSZueKdb5RwKwZePsb+ffkTABiJJ9HPhNZV83np/Tep0lIPEBr/2j6L5q9XhZxIF+ow8Oah6AjgVw3/OzRgBuYpBWPeHCcZ4AfHmmJiEB3OYtA7YSQkvBLYvG98Gf2GLYhzWg3Yh5gUMTDzB5AWt25gBLmJ1WdzskX8Wi"
    base64 .= "oYUJwMUEHFAMMGRdzeUQoJI66zS65hRoth2NDZBrWdD7rjjN7XdERPezWluAHj2zmtrsl9rn0GvFgt87L62YxX5nIz4uEpr+MVm4/4tYFkwAvdIb75iRYjdg2O9v/H/pTrbvjBIAJ/q4YJ8Du/PvRYOrNcAWggb6lACiLj7n4wvQjcmP0f+PNtrgIFsATAA0MQh9V0qRL61u4QVBaGIQmReA0maFAMQCUKb2P1wzLN9igS8/pgzhtITA54XWALsEIRG4uIEmDZnsQ9b6Giew3Ybcz0wEIHnnWJ3m9Y/Wwb9U1PDoOAYEJ8sIOBzY4hdagUN92wger+kc+F0VXCUAD3KfdUjXMem82o2mx2jfuiUTD2i+Ho5W9AOJ9BpZd6x+6rVCAsjqM+g5JqKvpKGWSAD2WOMrIbltYiW4/40Qatte6c33zCIC0LwOG9il30+sPw3+UfYfJgC5AKAO840q+xhTn0ggL+LPwGdN75cR+NYK8MLm/0dmGxIAjgb8SQ8mgKz+n2g4cEsnAM0EVBcAR3+17gkXjZ1VkABoXfK23TYBvm6PzwliBwb4bCF4ze+tAU8G1g2wyUVkBbgsQck/38ndgRMeeSXdr12PNDmoJ88kRIkrpjuLXuzYrKcXWhJeuNuMXm4aLacansxuPzKPrynAlX16rOxz5+m5wX45xo320/06yq/AsfGoQr9PTHJd5/RfvS+Thc+N0MFBAegDAvDuhTtGsh3VAnD3PLhPOuGhec4CyNP+6vvrOxIV+vAiVX0iArBaPQj6kSkvQpremPV5Emp9K0oAPxYCcOnOSABl1Vta9mhATQRCAlALoHVPuHi8EgCztWr7PIDb4o0BAYRuQEAG6iJoTMARg103boHrLVBSMNmDmkEoAcENuwBdgfSpuQvhp6deT+P/k1an0WxH2F+N/ipLrzRp01s+UXqmSeszgeUMkTOpiwsnsyRp28PImZC068lpx+1wTD5KDyO4rycfg/tpnL3WB5Bz"
    base64 .= "aJ89pickh/QyIuPx9Twdn4/77LmH6Hm43kPEbD+sTzBpCANXCUFATm6GG6wkJOkJwQcsLVFIolK7vuntj72aYiA2IAATAHSR/yjdV4HvCKCAlscRfrFpr5r+o41NJEwCrNkR6Hlgj7eJS0ABQRsExEFkgQXQ4mMAWBJMZweWPIDWPYgAsBdgmQkAqlkfa3i7jbeHZKHH2eP1eo4I1B3Q1GMhAh5dqOLJQE1L/SRLQKyAtTuBxjFgTOCVt1fChHtfhItvegouuvlpuPTWZ+Dysc/AlWOfhX+Mew7+Mf45uHrCC+k1E19Ir5nwPFw78Xm4/rYX4MbbZ8JNd8yCW+6aDTffNQtuvms2jL33RRh374sw9p7ZMP6+l2DSg3NhoshtD81z67c9NBfueHge3K7yyMtw9+RXqeLOvVNY7sH1Ka/C3Y+9QglMdz32Km3DijwoeMz9016D+6a9RhV6rND+ya/Q+VzBZz7cj+fR9V6Gex57hdYfmDofHnv6DTj/H1O4sAlN7MEEwK6DJwQHdFoWccehZSTdks4a0OOrqYDI3dMW0P/b+f+OsK3Fx65irP2jjL/A9GcSkCG+SAQu2i+mPALbmPQKft0ea/tANjP4lQCoG7AtBgGVACgPoIWXBS8d+mtNBMJMQJ8IJATgQOq1eAxq1fhs3slnTAwuPhCB32j8UDQ+YIVfKs0fIBPTuQRm5KBaA7uBBqjE1YHjWndx/bv/qOA1Cl1Ht9t7W4krFBeS+Bw9L95W6P4qLy/4hKsXSVyBga3BTurFMLEQXXbxEl9HwVgBJFgQBQng0L5w/xNvCAFo9qcGb43FF+f8mwk+fY2/qMvPEADFAZz29758IAR+bxF8qpAVIASAYwFcN6DGSyQRqEXHAJAAtCIQTr1dMkgIQPMAQtDH4OdtntlR1M+LicCCnmQfPQKWBNR/tL0DPkgYxga0+ymsIaCE4OMENICIxq7LaEIpOMozE/PQ4uCTlrHghd/O9e/MjMYy"
    base64 .= "cQnu132+TJYftbivfU7Mc1FFZFwX0fPtshedP4HLomF1JHweNMuxtiERQGcNRirAvXkf5CKY7dwtKv6/xAU8AUgs5NB+8OBTbwbzSOjvpoE//P3zTH8kAAf6cHy/jQM4iyACsNX+selvLQR/Do/9DwlAugGxHgDGANr2MkFTnDCnZlPSoucFEBcgUzrYE8BBZ1AmoE0EsmO2LQmwdi9AAPacPCKwwl2KLn+gAAlYMvBEoMSgJBASgS0pplaBDRY6sBUAXAyscFnWBdB8brMHqZQq0+1BLUNzPx7LoOMZ/HOxmOe0xwdkYYZDW/Ki8mjgJlPBwBwRANb168zzKaqmVyKwoFff3mp8t9+Z/XIMpUxXUw3Eh55+mwePaU+O/Gb2PQkSfkjji8+/GefuK1TeK39svwO/0fYW/I4AULMHwFfQx0lAMQH09qMfcSxAaYuvCYjdgBgDkFRgqQp8kesGDIHvhYOD2IdrzTpcD7W/dPmY86wF4D5FCOhuCLL6jpYM1K8MrQTXc6BEEAwntkOJTU2BAHQhwEhLS4Ub3UZJR7vC4zxYbWFMBbgfvehqGsr5vlKukpOmN0uKsz4rrfv4hicI+Q5RXQQVrZOIyTnPzH4Pkva9pEcErQBj6uNkqAGwTQ+JkoI5XomDtkuFJKwT+Njz71HquCVn/e1QXH1/P7jHaHyevDMgAFvlxwQAVat/GPn61goIAB4TgBGNJ2gMQAmA6xwQWaIF0MIJAHsBaCyAJgJxDOAiSQTCRA1lbyc6iIMLNTpfjsFvCCEiC5zu2ZJBbAV4ApCXR1+iPEvAWgs2VuDJIHYLOG9A4gRSXyAGGIPMA9YC2U5rxdtYGMQCWNmncxsoiAuCPKp5aEkqrIWg4q9Hn8GoSP+sRAaGCNACwFLmyWG9uainCwJGvv4+NT2uh8lKTBIq1ZB0GAKPz/4QtoGvIWkJwGl+Y/IHJGB8+yD4F0X8SQT0H24Q7U/rOfgIu/mkqy8QIQYLfLtN"
    base64 .= "SSB0ATSJqnZvtrS6pQcBZXrw8mqZHZhrAmIMgAkg1O7BcmDWcVdOTBT5loMFv+5XApDuIidsIVigk1mpBEDWg93HojECzRnw4wqk69Dkq2tWobcMjLYOgOzBFwKftwUANjMe2bRlFS2DbgOX9nksadkJWZUcVGJSsS6FuhsYA5j2/FtCANIV6HIGJA6g6yUuuCdFSMRFiEQJBKsckbbsPBSeeXkxbG1mArC/kyoP6/cr8IOIv8n4s8sW/BbYgQVQiACsVWCBH++nZSaAH2EmoCWA8lpMkGvhJcHKqn/BqcCWAMI8gJgAbBdOTAB5JECuQOwGGCGQW/Db1GNPBvalstZCTA7eGgjjAto15d0DQwCm4pDV2phe7DSuAbDbb0Gv4NVceJcTb9bpOAjyFywZhUVV5HmlT51qJjirwBJKbGGIa0DuBhAB4OQeCVZJxvLnpoy4mvM+4u+tAK/9OWnIEoHbhxZA5yGQraiB2W+tgs1NOHxcND+BP+z2Q8CHyT7Gx1crIBi08+kEYEW3u+MiArDn6n53Po4Q3JnCSWdgLwASwBBALGTRAiiraekWAHYDsgXAaaI8PTgWBFEXIAa0A7sz/ZkclAiYKKxor0AhIgi3WcvAuwjNsJzcAiYHZzVIPMFrf3EhTHahcwese2DAhIL7VRs7TRuVIfPbrBb2x7CLYSc/KaTV423yqROvmmf1LkyYWRdeJwx0KhF4C8YSAFsAXMpLAC3+v3UJrBvgYgJG81tXgNY7Dk6/UFWbLli4ATY14vBxjfwrAYjScGZ/OJVXQADG7Nfx/EF3nmT9WQLIA3YEcksAnjA4cIim/wcbm+G1NTl4a0sK3z+T5wXwYyiIAFp6NyD2AmAqcEgAF0cEEGv50ArwQN+XFcDxgMI5AloC2m5DYPtlo/kj4lAXwO63LkFQo0AtA0MCTssGvQiqoT3IPeBC0CsglTw8qXhiyQO9nOvAbsx8/xzGhZF1PkePNSQg5KRWinMJdqoL"
    base64 .= "8DYk7ftKDgBbAAxyqZUQpwTbgKASA7kIPHmIiwXgtsMHwEFH1sE7S7fABiQAzfjT3zWyAAj4lO8v2t8Bn4t42FRfB3rrw1sCoDiAl30SgpBAYDFsysF7GxD8zfDy6hy8uSWF75EFEBEABgFbNAGgC0C9ADwQxscALAEUAr4CXgKBAnJf3MHGBCReIOKBziCme7h1Ab1oELtdM8liArFugXcXvFUQE4BLLbaBQwc2A1yZxFKLlYZgLkAAFtgO4PaaISnwM1iLxO6T8wK3QLfzdd39lYyMO6A9DpicM33GO0wAZAFwHCAw+9UKsIFAWjZaX4KBJI4EqiE5vB+0//oI+Gj1Lli7mytIWfK24LeRfx3mGwT8XNUeTwCc1CN5/p8C9hDcodanT+MaoNZfsLYZXlmVg/lrmuHVNUIApzMBsJVEYyY+AwRQOvg3OhiIagIKAVw0fhZsybMACkno+/tt3DvgCCC2CIgw8stBO2ArAVgLwu7PIwJ2CZgQvOtg4wOOAGzXoSznBQoFWKrZYw3vwRwD14Lf+PD2HCUKC26JUeRdK48AQsIInleELQAgKwAJ4OkXP+A8gE6Y5yFugJr4MfjpxefsQGfu2xGBRAg4clQmEGnfH7r++AJYsbkRVu3g4eP2N7EEEAT+rMmvwb59mPsIWqv9nVbH4F8E/kLEgIBHawHPR60/f3UzzF3ZDPNWNcMrq3NEAO9sFQLQICANBqrBPIAWHgPQ2YGRANzEIGgBzGYCiEx7YnIHeK/p90UKnhwEzHGXogG4tQ7yj2NLgYHvr6Uvmo5ZIAJQt0FJQJKMPAGoJcCAd1rYauIgmLcv8PN2u+zAa/z2gmZ8BHhc5ueBfMAHRBBaE/Yaen91AVCwb/7FBUsg27EfJB0HmSHJPvjHmYCs0eMhxm5UIRdZZa2P26nWwtAU6+h/7+TrYFMDa39Lymo5Bn3+JuHH+vwO4AEBaDefB3tAABL1jwnAS85bABub4Y21TfDyqiZ4"
    base64 .= "ZTUCvxleXiWyOgdvIwGccYu4ADpwCgmgxXcDYiIQEoCZGIQsACYABTOBfqsv18QkoASgkzf6wKASAY7v9qTgYwVKHjanwLkJljzkuo4g3LIQAm7TgFMgYRDR9xAYd8CAyIFpRy63ensu56L2eZo/IgZLFHmugj8nvo834f02skQs2LU+YnDNfPB7EuDjyA0QAtjUlMKbn2yCr3YbBkkHJAAZKmznA9S0X0mB1eHIblisrut8AHoeXuOgM6D3WfdRGnBg+mviD74vLrUXa/rlZ/ex9uehvB7ctJyyNAWanYb2kk/P2wPZwNtQ67+/gY/BzwVrcqTxEfCviOZHEsBt81bl4M2tKZzUA8uCayYgzodYjXkALdwFEAvAzQsg3YAXjp8Nm4UAdLSWLqsp50ZxRdM2xZaAtRpiCcD+qdLk4wXGarAaxxJA/mAjExgUIggCgQweAv+a7c05HwA0QT/jDhQUicgr8LXXwFoRXoN7UZB7gvDdiAH4lZCCyrsW/IYA9Jl2Ak3Z9c3fXQPJIQOlIAgCGZOCcP4EnVBEi4VoLQJNhlGLgd8NXtbaBEMhOfDPMO7h+ZQGrC7Y0i1N/Lur9hcC8ME+H/RT05/BbTQ+WQI5WOg0f0gCKtbE/wBF10XeXNsML6802j6SuUoAFANQC8ATQOYzQwAuE5B7AS6cwASgc7BjvrYFuTfpvOg+IgFLEgUIICCKAvs/TQoTQGgBhAQQ5wlYbawgI8mhrNlBIgCK8wC0281KYSIItymAY/CG63o8WxQagIyu76wS+Yy6Hn2hFN6PowdvvGcuJK2kLgCO98CUbwK0DAsuID5gSEExVzOSBGcIPqQ/dPz2ObBowx5YvQvof06Ebt4DF/QrkNqrfj4RAGprEmv25wsDm4/xWl/ALwTgAn1rmmGO+PoKeKf1VzbBvFVNRAAvCwF857QbJQag3/EzMRaAg4DuB5aKQGgBbEICsMA2BIA/ZEwABcnAWQnGitjs3QpHFmJJ"
    base64 .= "LJF9VgKyiAgAP2MCcIlFpgBJaP57AhCtypp/B0oIXtulhuKTg0wasUsOUuBphqAcI/vsMY4MxDoIAV6AVAoSji7H+zwBYC7ApgaAbXua4Nv/fiUkX/wDJJ0GiHaX0mSBdreaH7Wg7zXgGgG4bwj3KhzSD+564j03bJxTw43mN+CPK/barr0YzDHoUYIAYCHgi+mP4H9nPWv9OSvUxA+1/ryVGARscoFAtADe2KwE0MP/L6gmYIsngJrfZMv83IA4CAKnBvv7uFmwEVIGs/jyFuCfSgDOaghJQ0HuarxLQIiP5W16bEAABawAJgKOG9CyJQCXE6DpwjEBaGTemvWo9XM5l/mnwM4bqaeJNnZcgE5SEh2nM+WabeE4gX1JnOZrCCXYbkhKU5Ll0yYD4ee25hQWrd0OPzvtGorxJG36UvXkpDPOo6gWgZYh8y4AL+N7MTSlsQTt+wOWWvti+WC4+u45PGJUU35NfX/9TQONX1BMII989ljbh/vUArAEgD6+mv2k9VewIMA9yFXz++28D2MDOXh9cwrfPV1TgZH4OA+g5RMATg5aJjMD4UsgFYH+PnYmbEyRACxIRQqM13aksI99fA0fT+BtPiHEH+MB7ywHsRJCAgiDj2wJ8IuIg47CAKD1/dXfttrXAkyG5+YB2g/t1VLkrh5AMExXRxCGowOD0YNyHQKqIQodiMSEwecHRIMSPZcll3ifvcfaHQBbcinsyKXw0JNvwR8HTYKSb46G/UsHQHJYP5rmm8qaYemzVlgWDUlCyp9hibNDe8Pny4dA1Q/+BkP/+ijMfX9dXjcxErL/bcXPL5DYE2v3mACsWH8+FvL35RzS+qua4UUEP2p/EQt22mb28/YczFUCOMNkApKlU7M3UzK0pfcCDP5VWBCEJwb56y0zKQbAWVv5YLYA1h/b//DmJSBC8PsCIjHHkxjyCNwHBX80g4xdthaAxgXUEnBdgK6ysPjcxmTWWYbYbBcAB8OBZZBNVNhD"
    base64 .= "h96GdQNU8rfp+Z4kGLTrsYaAqxdglm3NgX2QS0wStD2oO+CfffMeoOpBWCVp2YbdMO/tVTB91odw3/Q34Nb7XoKrJjwHl9/6DFx26zNw5bjn4Lo7ZsGkR16GR555F+a8swaWb2mkiD/2Lizb0pQXxNXf1wX6rL8fEQCb+2gBcHddIfEgz4/4K3G8vrYZXlphxILdAb4J5qxA4W0v4fJKf86CzSl870yeHNQUUN2bbekEkJQM/hnWP6eagEgAGB0+6EwYc+0zxPA2bbNQDnehrh0mg1Czx8t2xJe9riWAYJvpaWCtr+LJwKYTay4A+f95tQSZANRs9uARMCqA9gFiAv3uXG7jLhKpEtTsxVQI2iTj8vU4JgwtLMJiwR/fhwStDVuMxG0TEpLnxcw/SwyOIMRlwftg0VTcRl2Ee1LYAVw7EVOGcegw1g9QwXXchxH+7ZDCxsYUVu3AYJ8v9IrdsvT/F1fR/r5Bgo8dqGMAHPvz9KnA1+1G0zvwb+KkHtX6CGIFe0AGRuOH25voPJYczN8oFkC7PhQXoYFx6AKUVK9Lyga15NGAtT9GFyBL2V1aEKQHVF80BbYKASiLhyAPAWzX846JxXYFybbCBOCvq9ucuFiCdxni5KDY/HddahJhV19ZAU+amar5iIm/qxk2SskwB3QF9G4qwZXTyjtYggtLcfE6l+fi0lzNtM9uR1Kga5trOmJx25VQdJs/1xKKliFTq8GRAi0z2Ol7CRnwsnV3CrgSErhkC4m7J/H/h/9HBr93r5wFYEjbEYBIYO4rkDXqHxEABvN8YC8EfaD11zB4Zy/3BKASrxfcLufNFgJ4dUMKJ/7pBkja9fUBUnKNa1cknesOinHTYtr+5TXfxsonaO44AmjVE/5Ufy8sa+BuQPxRP95oSIB+WC7VXBDoZmCHfREWybTN+MnnFiIAsQZ09hdcLkQQZA1I0NC4A5pUxFaAmP+R5teIufr7Tqvuzi//ZUGqgFRAK+g37wbY"
    base64 .= "sgclZz6b5VOO0WV3frMDMwOar63rmwTwWt9Pl/UaTEJiZbhahLG1AtE6CwIcv78LZgoRMEmEwURykYQ08f+nJEDa3+b6m9iO/c3VAgi0/acSgLEEPkXrz1yG4Ect3gQvGhJQrZ4P/pzfLsfjuUQgKwHmrknhqH/DXIm+rigoJciV1i1MOv/lX2LctJzWqaZ7pvPQJkcAGPFt2wt+1OtWeGNTCvPXcCFFBFsIZv/J0iQk4RM87H77QuhLEZwvRBID3ZKLJwgW5yYEPQXeFfD+v3b5heBHXx+TZHZJ5WAVNH93QwpbG8CATItuNjsgbtnNIN+K0gCwpSEH25uAzo+rA6OJvaMJYGuDB7W3EFRisDOx4Dl4Lprk9rq4jrMhecujkEURClkAaBmYY7z1w4SgvQqaeMQxCrYS8P+oPSzWAlCrzBJAoZz+WJvHLoCCX2ME1K8vx2CEn7U+ApflRSIBD/x/Kgh4EQQ/yksrAWYtz0HZTy6nXg6XFEUJcrVvJ8lfsjFsWk7rMvDwTEn15kyJIYB2feCoX10BL69NYfYKIP/p/Y0MuBjMft1O3sBTMHty8BaEgl+FCMORgI8buE9LJAp80f72OM4t0PRi1k6aA+AJwKfI4mSiCHYMii34aDM8OmM53DV9Mdz9xCcw7aUV8NaizQQoBBr6wQqwLQRO1vJb9zQT+HEZCQOPRaC+vXAzTJu9Au5/6hO496nFMPWlFfDmws2wo4GvhwShVoKCXslE19VqUDLZuL0R5ry1Dh5+finc9+RieODZJfD0y6vgwxXb3b13NfNzaozBWxVcJBTJZHsuJVH/fleawtZGJDomBQ0WKtixyAf6/1heHYkSexEwALhec/8LBAD5d5Y6fJHm52Wfo89ALxAENF2Cb69rhrkrmmHWMiUATwL7ArW6BgX3o/VAFkSO1uesSuHZRbug3TcvoHRpN/Va+fC9mdK6F2PItKx2yIgvZUqrl5IboEHA9v3g0BPPgecW7YaX"
    base64 .= "V6fOjHpjrdfWgTbPI4N8sYEgv57zroUhgMCH3CiuhloJ4ho4C0HjA2QFMAH4HgDp+5eMOeoz38madOnGBvjb2HfhmD9Nh8997XZIqm6BpOIWSCrHQXLEJPiXr98J3X/zIAy5aA689M4myqbb2czARW2/jSRHnwi+NVsa4fLbPoDj/jwdPv/1uyDpPgGSihshKb8Okm43w+e/cTd0//fHYcjFc2D2m+sZsAgmAT8TiXcb9gBbDjMWrIW+578Epb+cAtljJkFScQMkFTdDUnkrXffAb94GP+73BNw2eRHs3JOj51SNzqTFVsyeHMDsNzbAd8+cDj/sNx1+Nvhp+MmA6fCDPtPgxbfWA86qFgch8Vq3P70cTuo5HX408An48aCn4CdDnoOT+j0Fv6mbBR9vaIKVO8C7ABFp22KcVtPngd1k9qkFgO8HxgPmr24i4KNYwBMBFAD4rOVNMMsSgSMMFrqOux4LKrrH3tgEXzpyFCSdKAXYEUDSuXZKDJkW1zIlQ1+igAd1Aw6GpMMA+FzFYHh0/hp4bUPKfajyj8SBFPjD8A/NPzCyfT4hmIouMoCDc7v9MZYQSMzgkI+RHMx1PEGoi+GJgWMEbBl4F0CSf2zGn1TIuf/5FdD5Zw9BUjoekq4TIDlqIiRHT4Tk2NshOe5O/jxyIiRdboKk03Ww3xHjYMil82B3I0BjjsHPZjlr9CdeWgllP74bkvKJkHS/DZJjboPk2EmQHDMRkmMmQHIsrt/BpND5BsgeOREGX/QKbN7RBLtzQirqViBS0xQ2bGuC3ue9BElXfIbrIemO17qdr3n0ePmcBMkR4yCpGAtJ2QQ4+neT4fE5K4ngNrp4Ac9ngNseem4ZJO2vgaT8JkgqboWk9AZI2l8BDzy/lKwB6wrg95r99hb44tfvg6QESecGSLrcCknVbZC0uwlOP38urNsDRLTYK+P8f/kN4xr8DPAmiexzoC8mAo36o6vw1jr20WcsYz/danUCP21n"
    base64 .= "/59BzoSA4M8jAQW/EMCsZUwqug0DgBNfWCZDpS0BjNyb6Vxze4yXFtcyJdX3ZcqGSxBwECSdB9H8ctc9+ha8tTV1far4z2cGbYJ31rHGdYB3Jr7fZk19BbuzAAoQgMYO7HEBAViy0HOiAKHPCeAgoI6wQwJA8N9w/4eQlN8CSdeJkByPYFfAqtzBBHDsJMggiHH5qAmQdLwJflc3A3buaYYdTex3I0imzFwF+yM4EVTH3wGZ4++EzHF4HSQUOf+4OyA5blKaOXZCyvvugKTjLfCtUyfDxi0NsKeZXQq8Jj7jx6t2wDF/nApJyXgmp2MmQAaJxBGLLvNz0ucxd0BSehNku1wLEx77iJ4NLRV1CZAAHnlhGSRdbuRzj7+Lz+t2C0x7cSW5Ggh+jIvgEOKFq3ZBh59PgaTbnfR/ytD3QQK7GX5ZN5sLgO6U9F/Jz9Cgrf8NedSe9/WbfPBP/XzR9PiJ52BCDyocDPLNRKASSHPyyUAngAuIGeyeJBzI408jM5c20fV134ItKVx4z5uQHNxPMiCVAEbhzEB/ifHS4lqmtOZCYjvtBcCUz4N6wKDLnoJ3d6YEfNt9gv98/AdiOSX80fCHxx/bWwLe/7PAz6vPHrgF4bkx0ElMHMGRAmkdDQz6pCF1AzgBKEd+7wtvbIRst/Fs7hN4BOzdxkFSditruLIbIel8HSRdb4EEwYrgPf4OSMrHwhG/n0xaGwN96A58tHwHtPrOvUwmx90GmeMmMakcMR6SkqshKUetOQ6ScrznrZAcMx4yx90OyfF3kxn/lRPHw4q1u6AJUnInUPlv3dkMx/zxEUg6XQvJ8fiMCG4kqQkE1qTsZkjKx0FSeiu7AURaahmMg6TyBtiv63h44ZU1RAIcCGwmq2LyjOX+uyMB4PWPmgRPz+NjkSy2NvH8fiecOpldoq/d7a2ikmug8jf3wyebm2BjA9aK8MN+l2zJ5axbpr9vEOgzLoAO+VUiwHTe11Yz6F9YKgC3"
    base64 .= "4JVlJoZmmLnckIQjigJgF5mx1B/vriHyxrYUel/4BCStcVow7QKsSTMVI/ZmS2r+HOOlxbX9Sqv/hP5O1mYDtu0NP+g1Hl7fklKwBE0t363Cphf+89AyQNYOfvjI3CeJtHtsHeBLgDGBgCDkWkwOoUug17S9B5oX4AlAKgFtBwpe/bpmJpnKCBrW7rdB0m0CdPjpAzDmhgVwx5SP4NYH34MBF86GTj+9i81kMt0nQutv3QHvLN5KfjGa/wiY6ktfgqTjdZAcdztrSCSMI++AVt+7G4ZcMhtufeg9uPXh96Huiteg++8eZiuh+3hyL/Y/chJMn7uSgKnmP15z2DVvQtIJ7zseMqhxkVQQfOW3Qrvv3w6njJ4BY254GwZdPA+6//4RSLrgPSekyTHjIIMEgETQZQJ0+fVjsGFbI2xpZCsAr/3o80uFACbRM9P37z4Onpi7mgKiGMDE4/444nlIOlwFyXFIWLdB8rU7Iel2Gxz0rbtg1gdbYWOznzBG8/99EpDJ/osG+gREoCRAQ3bZt3daGd8tkYAA5J2bQYLugQUyAputggDgjihCoXOX50he3ZjC93qMozTgrDP/cWpwrHo8/LgYLy2ufa6kripbWtOYxa5AGhE4lLpD2n3jAnh2UQPMWQXkX6H2VyuA/TDPslhmCX9MfAHyNL3R7DHwrZZg8ZVfwvMtuQgRaMDQuAAuKcikA6/fk8J7K3bBQd+5B5Ij0YRGjTmJNGrHH98FH6zYRS++CoJh9ZZGuHDc25A95m5Iym4hP5nM6j1Afvuuxhwc+buHIOlys2jhSZAcOR4O/Oad8OI7m4LroWD8YOwjH8JB35gISdt/wOV3vU/btzey/49Bv7nvb4YD0JQ/WiwTiiGMJ+Loed4cWL1xT3DNPU0pXDbpfUiqbk6T7jelydETOC6A36/TLfC3sW/Sd8EgIBLXA88sgaQSn1fIj/4Ht8LUl1ZTei9e82/j34Wk5MY0OXosk9BxE8kN+fwJ"
    base64 .= "d8PUl9dRViBqfh3773oATBagEnTwu1p3QH5LVBw4QEcBqb67A3Gs9RX8Sxn8TnBdzHoiBqftzTFiBYTkkYPZqwCe+6QR2n/nQkjaD5AegBqZGbhubYtOAnLtpL/sny2tfo/GBJAbgJM9DKJBIrdMXwivbUpdlJWSKLD7RAMpEhPAfzZuf2utvgAMZAda1O55gM+fyYU0g5iFAYnQuieWwBUwboAGAv2w4Bxsbk5hzrub2JTGYB+++PjZ5Ub4+qkPO9BjdxgFwbCUVo4BgWbz1fd+yPnv0hWIYF2/ZQ8c+qNHqMeAtSn70x1+cgds2c2adGcTwPZGgO0NzcBWeAqz3toAF49/F3Y0p7CN9uVgRyNr6H5/mwlJh6shOR6viXIbxSt+XfM07UcQ4/EaLGyQ7r/hV78KScdr+XvRd5xExFT2szth/fYm2NYE9P3ue1oJQOIdePwRE+EJcQHueHIpJN3I5eB4xTHj0uSoW9Kk9Hq4+gGOK+B4CpcEFE33Fcdw4t+WfrfNXI0Xx+WrdrYg96Y7g1oB7UW2O5HtS8JtM+3xSgaOALy8vC6FO19cDfthJSSaOEWSgCqwC7D2pRgqLbZlSmvuoH5PIgDJBzjoTOh5/mR4dwfGATiTiqKu8iP5/lQfgMF/Mg65fG+9MQMLTdkkg0As8H1wyJKHP1ZfKksM7ArEBOADgegCYL/1Kx9thf1PuJuj+0ePl6DaRMgcNSE989zZ6SvvbUg37W5O96RpSolAzRxEw2UMzJEvLQSA/v/G7U3Q+V8fhgRjCg5QEyHpejP8asjTMO/tjdBEAX0GKQ7HxfMRiLTewElFqP0bcgA7djdDyc8fgKTyJsiQ+T8eUKN/8Rv3wnvLdhD4MT+Ako6014B8doCVW5v43G5KbhMgOXIcJFU3wcz5bN57AkD3QgKT+MxH3QkLPtwKb328Gb6IREaEdluKQcvk2Alp0vHqtM/FcylfALtQlQBs6bY4A9CDP/wdyc9fw33v"
    base64 .= "BHZj6hcmgBj0urwPQliCRBDvM9usJSDrr29NYeTNcyBpg6MApT4CEkCXUZgde3OMkxbbsmW1vbPlI7guQMkQwPJgSbveUPXTi2H+WiA3gMGv/bLsAlgCUBLQH3P+Ko76sjkYk4ABv3YJmfRQ2udMfhY9j0nFm5JsBUgQ0NQa5K7AHKzeyYGtLr95GJKKmzhYpj47vuwVN6eZo29Kj/rtnWn/v8+GR2Ysh3Wb2dzGF3+DZNhtEs2L3YAIyJ/1f4K69YhIqLtPrlk1jgJ9x532JAy6+CW4Y/oieG/lTkcGu5okEUgIAME57+317J5Q1F+6D8tvgJ8PZe1PGYSSMaj5AkgI+Gy4v+aK+RzfIDcAuwknUMDwxvveT3E/xhrufxpjAGja387ByGNvg/2OvxMeeH4lHP37ByApxXgGugcT0+T429OkfGz6i5qnU0wGWrMLKKcCu1bjFGDMxPSmvyVqTghD4L+6ShRE5NtbbWxNfdbYCOpI0xciADyGxG4vQABKAm45B69tTuGknuN5GLD6/zhLVsXIvdnyuh4xTlpuKx9SkSmtbeRa6GgBcG9AtvMQuGv2CnhtIwYDVfv7flQnJsFCfa8XlrDFgH26DNSYBEwpKLICwowwJQFb/TXvfCUAQwI+G1DrA+TIhD9/HM6QcwUDhADgu/ySozCCfhP5+9iXf/iPH4QeZ8+AZ+avpi607U0p5e6z9mUCuBcB1fl6SI4cawgAI+y3pewSjOe+9rJrofX374ZTxsyBJ+asIsCiZcFg5j76CZMXQlKO5jk+kzxX56vgrBtfJfBSajAeLyTgBhwJAdw2dTEkZTdBchSCH60STBqaACOvfYv2MwEsgaTLLWwlUCBwEuz39Tuh9Q8e4F4PCiLiuePSpPKm9Og/T0k37miG7TTnH4NfRwAqAWjvi47vcFYZ5u2v57wRfB9eEPAFII+BSmBV0BtwWxArgHH7J0YsCdhz8qwCv/7SKoDH398OBx57FiQdpF6i"
    base64 .= "BACzpbWNSXl9RQyTFt3Q58mU1e/NSncgVYRp0xvOOH8qvL0tlR/N+/7oFti+V7UO8Ie13S34o1FvwTqrIQzYAxIwQtvD8eKx6+A0jbEEKC1Y5yRQVwBz2Hfm4Nf1z0LS8Wbju0+kaDuLdPsh+LqP4+7A7rdAz3NmwcrNDZwGK2m6as4Pu3o+JB2uE9/aEMBxE9GPFkBhshH65ROIXH5T/QIsWrXTuRZIJlfc8Q4kZaydXUyh7Bq4/sH3aD9rfBlZ6HL7kRCYAB5/cRkkldelZEHQ97gdki4T4czzXnaEc/cTizm5icCPuQDYxXkXBx3xeHKLxkHS/SY48MRb0/eXbiXrAcdOYFdqPACICcDnaKAVgL8t/s5YkgtBpsB34LUa2GjvFxyA9yUG2EIAL3zSTIL78HwvhiQi0NvtWAPggjsWQHIwjgCkUuhMAOj/l9W8ipCIMdKiW7ZzbT26AUQAWhLq8AFw6DcvgOcW7aFRU0gAnIUlwcAC5r/340SW84uA/bv4YnB8wGt17QtW0W3hyDAkARVrIYS9Di4WID0CSgBoFazancKWxhT+PuE9aPu9eyHpfC0k5ddDcgRqRexyY9+YugjRSiDgToDksKvgxD8/Cqu3NlFQD0fqIfi2NTIJXHXv+3DIdydBUoopupRVmCbHjMcgGmRUG2NXIZnXt0FSeguU/fxeeH/5DgoGIsj+cef7kJRxhh8Tx0SySO54/GPaj+MPaPSgHS4s6b74DNNmL6P4A/YAZCjxiLsOTzlrphvbf/vjSACS30Dg5yQfsjiOuY2elboSjxwLnz96bHrb9CVEAESeruwXl3anqL9YAPi/xv89dudhzj5Zfzb45ghAoveBNjbgV6Ba0Ctg3Xa2LJ+XTyszkBBoOSfn7osA8BPglQ0pfPM0rAKEIwAl+o9SgQlANRfE+Gj5raKmPFtS3YDjArIlvlos5gScO+FleGNLStrdmfsEfE8CDvzafYMZXLFbID/Cyyub4N31"
    base64 .= "EiBSQMuc7x78fmw4Wwg5vyzr2rVUMCC4mV9WfXHRJdggEfr3Vu6Cv457Hb516oPwlRPGShIQ5teP5YQdl30n/nSHm2D0dW/QuX50XTNdD+MEC9fshhvu/QB+NvA5OOhbmJV3DSQd/yH97rdB5njUyhrdnwhJh2vgV0OfJu2O17z+3g/Y/UAN7Przx8HND3H0HQfrOOBTOTImIRz0g9e4ByP4VejaYDYiEtkksmD6/222G+F4++OLIKkcK1YKEgB+ToKk63hIurNbwK4M5hZMSj9/7G3ptLmrUpoiLiq4gi4WEgD+BjhGBAPEz1uNH4M/NvNt0K6QiHZ34DbgVy1Pn9FxzgKIAR+tz1ubwh1z1sIB5bUS/WfwY3GcTGldLikdelQMj89Ey5TUPJ6hYGA1dQdSl+DBvaHbL6+AeWsxHwBY25tYgAO5uAe2Lzfo19WXYmkTPC8/KFoEaDJS/Xcs5yyAf39DDj5Y38xiQE/7ZRvljmt3o0lF1kFFOkJQJyPBWACOAtzQkMLaPSkVPMHl95duhweeXgIDL54HpT+/G5LSa8mX5vTXiQzeo++A9r+YDKs2N8JmPF8KZ2zck8KWphS2Nfn++XeX7YA7pi2EoRe9CEf8/mEOCh4lZvlxEyFzHAfrssfdAW99vJXOmTj1Y76v5vkjCCsmwJArFtB+ytNH0JviJAh+fAb078+75W1IKjC9WYCNBFByLfz1lgW0Hwlg0pSPuReAnoODgNkTJsEFY9+Bdj98mMcxqPuBvQBdbkzbfXsCvLJoO6zHEmAyvgL/l/i/x9wPJX5n3jvJMdjk93aANxrdgduAlCxF/PykGZ4nEZA7IsB9vI33s3hS4P24ja9piEYJYGmOov9/HDOZal9w5J+mQ4NMxcjPVvdf3HCeABwXgJNGcFKQDBA6pC9cev/bZAWEKZeSV70PoYgvZlxZAnAvhZhyaBGsaoa3Feyi6d834P9AtsVCVoDpblICcDUDzIxEWBTzzSU7"
    base64 .= "4K0Vu2FjjqvZIpAxyKV18jB7cMwNr8N+lDA0iTLhWKNy8tCzC9ZRHjyOLcDpsHBq7zcXM4hpXD4OFW5mwOG27Q0ANz+8EL5y4p0cB8BYA1oACNRu4+COJxbTcU8vWAtJ97GQHC1xCLxf17HQ7fcPU+kuTL2lKkVIOlgshAgBy4AB7TvulMek94HGHVASD+YCPPT8Mlfya+yjH7ELYOMMX7sHPlq5Bx6ZtRqSLmMxq5B6ATLHjk+T48anSCLH/elRqqWAZImTbL4qwGfh5B36PQONH4qa+YHmtiSg4EbzXgD8HH0K2I1mx2247zl3LB+P7xKTgSeSfPA3w5zVKUx5dzt85WgJ/qn/X16TZruM3pstr+kX4+Kz0076y/6ZzjVvSqVgqo2G6ZFYA777r66CV9cBvLgCQqDvI93SSWQF5L0oy7xPh4lGWO4Ju440HsDaHgmAu5SUGFg4LsDdgyxMAnYa6hyZ6c+9sQkO/tbtUPKzO2Hex9sI8DwAhqvn4qChNXt4nPwJpzwKSSWnzVJwEE3jrjfAEy+toGw4BB0C4ldDnoKvHjMJnnllHQEZSQGB6ir1NDAR9LrgRUhKrvddhQjUiuvgynvfo/thX37ZrydDcgTuk9RidAfKb4SbH11E18DnJL/f5CTg9vHTFtG1CPQUa7gNkiNuhYNPuhM+WtsAG/YA3eOmhz7k/H5HAEgWd8Gzr2+g6wy77nVIOmMgEnsxcODShDRBa6XsVjj1r/NhVVMK89d6l0/H5rNVVwD8eVo5BGoAWDHlLfhZhAjkWqrx/b5meFY+nUVA98wxAah1IQrnhaU5eHN7Cr0vepLK3+MEJ1wDEKP/OEt2zdqkbMCBMSw+Uy1bWtOH3QCcMFQLJNZAcugAuOS+t+CNrdwjYM39fIB7n0+PdfsN8F1XkJqF8mPOWtoEr65qooChBgcV/EQAAQn4ngNHBJSWzJln6xpTmDJvDRx0IgbGbqDutUO+ezvc/8wyIgHKsIOU"
    base64 .= "LATsLnx/dQN0/CGO6Ze8eQ0KHjUWXnpzLSF6Ry5N/334k2ly2KUUP/jCCffBNfd8BBsbuN6ABt6oak+awk8GPMn1AcitkNGC5VfBuMkfEzgRgDVXvgZJZ7ynDiPGVN2xcNAJ4+HxuavpGK0uhILrs9/YCG2/dw8NG6YEIgpmYkDyVuh14TwiPozg4+e1978vXY04cEkyAY8aB9NfXQebpODHb4bNgqQEk4UwGImDm9BKuBuS7ndBzU3vwTvb0QL0JIC/ayE/32p3B3z8bRc3wfOLBdyLvSkfgt8AHI9dLNvw06w/u9gLXde5AyreatDnQO0/9b0dcCBp/0Ee/BT9R/O/+rIYD5+91n3Il7Ol1Su4WjD+gzA4UgvJYQOh4/cvhheWNMCc1VhGKQS2JQAL9IIEUOA4K/SDyY+Hw0PfWIsppNwDYN0DIgXrDpgUVCSB1XtSePaNjfA5DKyhlsRPBDOOzus+EX7Y50m48o534OHZK2Day6vh1ikL4diTp7I5TUN3Nc33Vmj3gztg4fo96Y5GSPv97cU0aX9xmhxxE4PuiImQlN0Ax/z+frhk4lvw9Mur4eV3N8BDM5bDr2ue4mAgpepKYBFzB44eB/Pe30zAw1F4cxdugc8fczPm9rs4AFkCFTfA548dTwSBlYbmvL0Opr20EgZfOhc+fwISFbsnmaPxmmPJlfjiiXfCG59sp+viiEgkgCvveU8IgJJ9+P9w9Hh47o2NlC6NFs1baxug48/uI8uDSAJ7CTCD8tg76X92+WPLyH+m395qf/vbqWsnhE6aPtDekcaORPc57a/LBHQGuwM/EQETigX/82IBuHsvaYbnluRg/uYUfjfiYc78Q+3vkn+w7796V1JW2ymGw2eyZctq67LUHVKdIvgpQILzwbXuBX0vfgre3iF5AQ7I7OcT4BXgVtPHYHeWQgHT0a67HzBH18WgIU74iJYB5ggoCVgrwEsOVu9O4YU3N8J+3W6EpAsG9yTCTmBE"
    base64 .= "cGHBjashqboOEMy03g0Df5wPwMN3b4Pk8Kvh9PNn0WQpy7Y2p2W/eCBNOl2Ho/BSzgREC+EWSMqvZVP/qAmwH0bYMbmo5CpIjro1dcN6EaSlN8G3ek6nPP3VO4EClDjLTv2187loBz6nAJRTe9EUx4pFN0D2WOyqm8TrR5DJzvn/eM4RN0PS/h9wwYS3yLrRKdDQyrjszvf4HCI2TAPGQOTt8NzbW2DZrpTSdN/bnsLtczbAv2BXJPYMUDxC0oYrr4cDT5wID7+1Hd7cnHqNH/1+HoRouhtwIwgNAZDI/rztMREYbY+AJ+CryLq7XgB6Ftw/d0MKNz61FLIdcEYkLPwhkX/K/UftP+T6GAef3dah/guZ0pqF2YoRmBRBVgCOlcY55v+lagTcPXcdVVIp9AJY8Ib7JTIcS3y+I4WwH1cZHT/RRXhlZTMNPkJrQPMCOIDocwZw29qmFK564EMGIkXBNXcfu/qk202j7yZCTiYwmtPlN8GhP7wL3li+E1bsAqqT99yCtelXTrgjTcpvThnU4yFz1K0MbnIXJB+fCIdy+1OKJRCQboRM1xtodN3WHM+ugxF2rFi0uQHgZ0OeguTQyyDpfrNk9nFAUu/jBjTRwB+5twzsSdpfBX8c/RysbkipXJfOj4BdeX+f9DbXE9AAIBLAsRPh0fmb4Z0tKU2R9dKKHLy/K4VLHsRxA3dActTtTC50H6xDcBMcefIz8PJqgLmrwZnY+juh2a2/EQfrQiATUFWTxyAmTR4BPViWdXuenPuM7o/26fWeXwYwY3UK3X51NSRte9K7zO80KjYsi1+7KenU/7AYBp/ptl953e+yFaOxKgrPHc/TJUHSrh8c9bsbYC52C66EEOwOsAa8hbR8nuSMRSDLwfX0HpzkoVoFgz3oXqBlgP3R6CZojwB2LZKFsDEHa5tTuHXaYmj9rXvYx0XNicCRvHk0tSlRxxHAJI7Kd7wOOvzoPpj1zkaaREP7w9Gvf+K19VCK"
    base64 .= "pcU6XEPaMTkSCUDyBiipBk1yM1gIl8tuhQOOmADXPvwhTb5KiTUmbXnd7hSWbW+Gf6t9kqwOCtoR4EUkfuCShZAEkCQwDbhqPAy98hVKeFq6Had25/wH7AlZ05zC6JsXQNLpGk8oR4yF7FG3wF1zNxGZaxFNJIJFu1M47aI3IOl4AwUU6bsRmd0GSdlE+Gn9XOoWnrlUgm1qcueZ/LlAowemu2hmXH8GZREDGZdp2yfN8PTiJnh6URN9MsjDazyzOMfniuh5KEoCTy/OwcubU+h96QuQtMaJP2QyVCEAsnRLqmvj97/YKCBY+wj9g9zMsdxnitVT+l32LEVUC3W15IE/BrSCOo8AIitBr22zxaIgk/X10BXBtOPXVjdRNVl2FTg5CPv9X/1kJ5x5/lw48BvYT34Nm/+oFbFyDybJUEIQjgm4Eb76jdvgjAtegtdX7IZtpKn92He8HnYlvr+uEaqvfAUO/R6a6NeRhuSqPTgG4DrypalmX8WtsN/Rt8JJfR6HJ17bCJtx4lVTxBT71jGtFnMZVu5MYX1jCtc9uBAqf/kgBw8xLRmvQ8+IrsqNgMN0k9IbKW35W6c/BvfPXEGa/pOtgNZPTuXdDTlY2pBC9VULIGl7GSRdbqCYBtUy6DYW7p63GV5dnxKRanCPBn+tTuGEntMhOfwfXBMQ4yLd0K3BKbSugJETPiDiQN9atXxBM9+AloGKYM4JgBH4uk1BzEDH5adRkADoGE8YDHR/nNX6dh2JYN7GFK57Ygns13EIF/00o/4o2F1S+1rLLv39f9O61B+eLavdwlMla750DSQdB8N+HYfCTU8sopxqSr8MAG41ej7wnelol9VFMPt0P0nUd8wWgHQPGa2DLwV3HXE8Ys5yTlp5c10zLN6RUnfWnMU7YexjC6HminnwuxGz4MeDnoMf9H8Gfjb0Oeh14ctw9QMLYe6inWQ5LNvBk6S6undShxBJADUtHvP6yga4/YlFUHflq/Druhnw"
    base64 .= "nR5T4NtnTIYf9n8KTj53Dlx8x3vwzJubyNde0yCTrkoRDR1P7/Lq8V5bgWZn/nBzM9z57DIYdtV8+FXtTPjGGY/D8Sc/At88cyr8dsRMGHXzm/DwvHXw8bYUlu5KifTwe76+pjk3f1Vz7uWVzTkkxFfX5uCR17bC5Y98Av+YvBRueGI53DB9OVw/fSUVfZm9Ivz98P84c0UOpry/B66ZshSue3wZXDd9BVw7fSVcOWU5XPzAYrh9zhaYsZyB7IC4Dwk0tIJeQI3gRpCzBeCPVUEScNd2IGfLwBKHFQX/rNUpTPtwF7T/1t+pK5sDf+rS4pTndXuTTtXfiV/7YjMt23nooEz56L04TNKyZ3JoPzjk6+fC1Pe2U2EFC2pHAu6l8hlZMaCDPHBDAHqcLrMfGfqVzuQMosgSEY6Pkevjy47VjhftSmEFRsmxxv3uFJbvSmH5biaI1Y0pLN2RurEGmlSkeQV28At2PS7ZllKpLJxPcU1jCisQ6LtS2NCYwnqMsOOIul2pGwNByUpmMA1WNiYSoKnYTDLTthRWNaSwLpfCyj0pfLQ1hfc25eCDLSl8tDOFD3ak8OamFF5G/93UvqfCl0uaczOWNOXof7qsGeauTuHl9Sn9VvM3sLDmj8x3+R+iJp65HOCV9Sm8si6l8tlz1qQwe00KL65J4YVlqYAZwauaOgKkbsflT8Rcp21GFORECnys3xaC3Gr5gvej+7Cg348EcOIp47jPXyL+HNSWbr+SwVfH73uxFWiZ0urJOEjCTZ2srkDbPnDM726E2Tj54qpUtHKo4WMJ94fEgC8r7+eXUoUCSvQCmGCQ9g9boBtx5xvLgq5lhDLGpIcCgYMlz7DbEbPdcNZZHMqMpauwp4EyDU3VGy1H5kVqF2oS0hagT18mW2ITMk4eBQnGJThtzAGa66TB1+JMODmqnIM+OU5jTeXY6BP74dHCMnGWwC3iATYzlzbnUBzBqiVG/2eMpfD/xZFrHJgzZKv+"
    base64 .= "ewDEQkAnrc5AV81uQc4mvZenDAk4UMtxuI/2W0JQ8Ot10BKQ8/RZcP25pTl4dXMKfxj1GBW4te8tdWvjeP/S6vlJ554teNqv/8xWWntItrR2NQ4X1n9mVi2BVn3gp/3vgpc3YP8w5JnqBDyXm/3pYs9z4HdayZuB+qLal9O+rFbr7+t67sWPBaPG4kKg5aIjIBGAOs00kgQGHnG8Oxa7QJmPspqq2+YW4OcaXseEJjx2HgbYVjSR4Kg5mqbaJNRoroQDtA6uMesO8Po/c8NhmTA1gw6X2QIgMUTBQVT97sH/lQCU74vbfQp6a9oT6BWoFrCxlqflnAe9AFxBjtfi9SYjej0OBAbXs8RgwI+WBgb9+l/5Ak1zh3Ut3NgWzG7F/JaS2q1J6dDK+DUvtk9pNJMwzpdWVrOXulGEBBIcMNSqB/xp1CNUYcWRgIojADPMMwY9HZsLtLPX5lH015AA9fOa/R7EPjkkkBj0RuvlEQjloZscdox4IxBtWqscx9eU3PUlzTkFL+ekcyqrprPaceuxxBrdgdcuy7r+3+jeLkGG/xf4HejZl+aIAPRaMfAV/F6TS9RdzHFeD0HmfwOr6Q2Yo/WnPjbLn7ZtURM8KRIQAEm4/pSQBT2nff5PcjBvcwqDr55F3X1JxwH0npLpz+7rXlRi+5UO/lP8fhfb/0HLlgwdiV2DFEBxZtUQnkugTS/o9fcnaKIFJAF8KfnFztELxy9h4RffvcgCUo0sKzDxRfT9wCbxQ19iAYHbLn3KmgTi0klNt5QlExV7TyUMB0RcVkC77+O/gzuWQBqZ54U0eKzNDcj5mmGA0/2vpOuNySzH3xv/P/Q/8t9L/5d0rC6b/7N+ZwZ+pH0/ZiGwCVid9kXQxeAnQDJA/XU8uJ9U+diLHoPb+VMI4GMWew0koPiaeh99hmeXALy6JYW6m+fR4DUe6IMjWrW+BZf6ynQecnn8Xhfbf6BlSmomcNdgTU4JgOYSQBI4uC/0uvBJ"
    base64 .= "tgRW+JgAfUaugWoiJQD7cnpgM/A10cO9uO5FD5NHAmAruO36vrbTuu+asgTDz+hjEvrcCqgQpGHsIvi+mptOAM/JuWEMJG/AjCEkR0pCbERm8vyquTWQZv8fLEh8+eSn4EcAOeAFn7o9BK0Tp8kRvHqMBz19yvUs+EkcMfhznzAEQBIRiiMh42bgMc9igY/NKVRf/yIkhw2ghDXu50fNL4qqYuTe/TrX3B+/z8X2H24n7Z8prX6KLQE2rXjA0FBIkAgO7gP/PuIRmLs2hRdXpvwiqkaKxWkylfzAk77geYkg5iUvtGx9WG8mFr4OnqfmrTVzlQzC5wyTWyw4HRngusYSrLtgSEK/rycWOxjGf5fA7Jb/pV3XLrWnPxbtbES/m7+WRNWDLjgGcqCdzfITC1G8Vo5JgUCqgCYCyHlAy3H4+YQ5hsGN20JywGP4WCUAT0ZO25vfE0nhhRUpzFmfwhl/nU61Kxj8EvEvrWFXFQPYJTXPJt3/8rn4bS62/z+tqs9XsqV1L9I/VuMBlF4pJNCqJ5x05nh45pNGmLM2dVqJgWKGdsonbTfLrOH8C+80W2TmshmLLoG/frDfgt/4jPH+eN2KXjcAZiQBAeSNavMEoMchOTAp5scpwsSZ8PvGz0rbnGY0QTKxBujZ8TglgKhbLSYA0uiGABT8CmRPCk28TwnAmvlIAA7MoXiwy6clBLIA7LpaG+KKuB4C/sR9L61L4bmlTfCzgfdA0qaP5Phj5qp3UdlarX0BB7nFr3Gx/d+0Dn1bZ8uq38LxAhpo0X86uQOtekC3n/8D7nttE02/pEByfqnRllZLOWCZl5yDXAWAUEAbu/MMmJxWLABwC6p4O+37JOefK9bA9lnFetFt6raQBaEApPM8YakL42IUBayTQs9mt1nQs/+OAGbQ2PPZZI665ZyZbsz5QgSw0IAfNTSRgoLaA5m2LbKgVwvArDuQG9IQwLMLwM//pFgdPtqfY+CT5GDuphTunb8J"
    base64 .= "jvjXKyFp1QsStESpj78uZRIYmuKcl9nSmhmosOLXt9j+M1qn/odlS6tfZ0tAkoQ0LoDWwMF9oPUxZ8PlD78LC7amMHtFKkDlwKDVeh5YXps7QClYTFcUm4JybMHjDVDUP1YQaZT7nwAtFjomuj7tc8E00a6a2Ra5LvY5dFvw3cXCCe7n1nN54I3F+ty4rt9VtbxKcI4zt73/HhKAtwKYDEKz3QOcSWF6AHiv1R1hONDLs5r7OjdCrq9BSf/9cjBjZQovrk/h3NtfhwO7j6SuPv/uUbZqmimt3Zstp8k9nk4OLmr+/9rW/sw2mdKa53j4MBYR4e5BcgtwCHH7gZAcPhBOPWcyPLekCV7Z6PPHAxGN6V98r1EV4BYQCgQHMKN9g3UBQQBmRwAGoApiKzSYJPQ79RlVHCgDgvEEoEkq7jkcMcQAL/CcwX004y5fHMgNAVigW/B7kIuJLZ8K5sIkYDS5xgMM+C3AnYiLQAQgkkcAsoz30+dXib8jav05G1J49L2d8PPB91Jqb9K+H8/oa3qkqKsPM1dLqh9KKmo+H7+uxfZf0b424IBMWc1dOKVSFmdWlSQhDhDivGvoEvSEspMugmunfEi9BC+tThncZgAJA9ZH9mOSyAOMEbvPE0CYq+6O1bRUAl0IaM5kY3NTxZ7/7OJc7pnFzTlLCk/b61kiiVwPd04eKQjAKUDH+2Itz9eIkmFikFgAGyArWAttV/A7n562ccIOAzvU9gXFEEhMAAxyCQwaoWdSjS/fx31v08+Ppv+La1OYtTaFsyctgIOPPxuS1me6ufyooo8SQBnO6jt8b6bz0OviV7TY/h+0TGndpTytEo6x9sysMQLqnz18IPy6+l546PVN8Bq6BatSeE664J51lkEBC6EAAbhlCzQyo43f7iTn89HlnABA7uVD8OfgqcXe/HTnWNDhuuSdu6QYBbnT9AJMTbAx1wmuJeL3ibm/L23oxHTLGeASePVTQW0IIDDhHQH4bXq+"
    base64 .= "09ruWB/hzyMAt936/XH0Pzxen4m+uyVKes4czFqVwrxNKYx9YRl84883Q3Jwf5q5OtT68o7RFPe1O7Odh/SK38ti+3/YsqU1p2fL6jbxUEuca5ALi2rXDPUStOkFXzliJPT++3R47O1t8MomIQIiAN9nHUTGLZgLjQIzL1A++FkC8DltKuDUKLOCSExj93IW6IYqJA7MqsnlWjZfne+fD+x9i/WDGTjY7ccJO6rNfdR8XyTgAGoA64EakkIh4Kp2j0HP2zj6H/Tr6z5DKA78IvS/Mv87JD8ccDR7XQoTZq+BX9fcT1PUJW16UKCP+vedv08JPnvZ/ax9f//S6hPj97HY/jtaWW2XTEndczSACM0y94PpOOxqytRCt+Cgo0fBaedPhXtfWU/jCXDGlpnLkQzCHoLQTTAvjLxABHC1Eky3mwO/7gsA6+MACkp9KUnoHkoQRsPrdUjz59wzOCvCHIvybBSRD55dz3Xg9ll49hi9bkwACk4FVCGJgZwPXo26C/hNJN9e2xFDgWugkAUi/0Pd55YLPBcey6AHmLEipbJdzy1P4drHF8GP+98J+2Mtyja9g3H8SgJcr7J+L09qWzsuqaj5avwaFtt/c8uW1Z2XKR3WyD9SdeqitSZqi9VZsQ/385X18INeE+Hi+96GJz9qoGAhDl+ljEKTGmwBbAFpAY7HWfCr9o+tgEJiNbwSAoqCOq5C48gi0tQOwBHwLeDDczQo54GjoOdnUctEnslpfgMoB3KxXgxpeLAjGI0pr5/a1VeAABS8jkAK7TOgtrn6+Nx4P2sJIFFg6u7MVQx69O+xu7juhhfhyN9cBwkW72jL/foE+DypIa2fKR22Kulce0r83hXb/6RWWn1itrRuHplp5TjfgAZsqBqrSA0knXA8QW9I2vWFQ79xPvxyyN1w4T1vwuS3t1Ey0Ws47n0Duwo4Fv25JSC+NwfsqMoMAQ19fQFeQBoeuEwc/ryYBBz4LQEEx0qcQLWcmL8W"
    base64 .= "jAER6P0MKXhg+qh64MMrCYjodj7GC7osSlQETAEyPzM/pwN5DN5Iu3ugMmhdUg9tz7lrKzkoqINno/gJ3xcFtfuzS1J4blkKM1allLzz0voUnlkCMOnFtVB34xz49ulj4Uvd6yFp0xOSQ/tDgqW6tGgnFqFhU5+AT65lWR1aluOTTsOKdfz+l7RstqSuf7a0blkGU4ip5LiZkNH5dZJJ2L4/zUmIcxEcdOzZcNwfroeTxzwK5972Gtz8zFK4/7VN6fSFDZQGii/UvA0sL29KMZ6QYkwBLQgSWUbywPJQJHgsbjNCxyDJyKceN3dDms7b6MUduzGFues5DRUFX2rspkKNhufieSh4XzpuAx+H19Tnwe0vrkvT2evSFD/1e9B98Zx1fA4uO/HP5O4zZ0OavrQ+TV9cn6Z0vP2u/rjgWV/aQELnyvdkwWPNObiMzz57fZqi4D3wXnQNeT73zHIe/a/XM+Cf+iQHj727E+6Yuw4un/wRDPzHDPhJ/9uh5IeXwf4VdZC07cvaHlN41TrUcvREBKQg9mYwyEeWZN3zSVntd+MXrNj+N7T2Q9tkSmsvy5QP28TTMFF9ATOyEAlArQMkBS4/Rr0HrXtRQVIkiK8cPTo9/Lt/T7v/+h/p93uPT39ZfTf8bsSDcPI5j6Vn/GVaesZfH09Pv2AanHbeFDjtvMlw6rki500J5BTcdv4UOP2CqXAayvlT5Zwp6annspx2/tT09L9MS0//y+PpaRdMo3U67vypcOp5U9OTz5uS/vncKenJ501NT0E5d3J6Kp5//lSWc6fAKedMhpNRzp0Mp50/DU4/H7c9xtvPxfOmpaecj9eeRvtRTj1vKpyC5547meUclMf4/L88np6Oz3Ge3INkmtx/aorn6nfE73a6XA/lNPk89bxpQOfhNeR4/V50D/z/4bNc8Djg96bveu7k9ORzp6Sn4PeT65yCn/T/xf/bVPjT2ZPht8MfgJ8NvB1O+NNNUP6TS6Ht18+F"
    base64 .= "f+lWD0mHwQz4Nr0gObQvWX2k4eW39oE9GcKL9fq7jNxL1alLh83Zr7Tmj/ErVWz/GxvVGhx2fra0bjmVZqKpyKr3EvglyOPFRnwxzbg6TToOTZP2g9LkkAFpcnC/lKwFfKla90mTNrg+IE3a9k8pPxzdChJcjtfj7fjZj6/RZoAIXke34bJZbyuC23S5bT/wx9H28B6telKaNBEabUNyE9HjCCS63puKsJK45b5pnugz0XqflI/D/4mKuU7rPixt8Dx9NhG3Dz/lWDzOXRcFz0PNLc/o7qXPLr/HwX04YefwgZB0QnK38R83TFfAL9N0Uayolkx9npxm2AtYoTp+hYqtJbROg1slZXUDM6W18zB9k8iAio5wz4HmEvCnJn3oC6OkwMsULKJpzTEPvJbzwZ1mEQlcDrPNLddBpmxYyoLLnFueLcX8chFcLq1Ls7rOuefRdWshW1oHGRQb56BnFCvHB7Qike8SfE9/3UyJDnZRke9bWpcmblmP4YItOtMzXoOvnX9P/4nnyHlkkdl70HX1WeT/UcvXpf+9fqrI/4X+t/p7qfDvyZWluEAn5e5zVH99pqxuwv6lw74XvzLF1kLb/mXDTsiU1v4tW1r7GmUQ4iCjiuF7s2U0RRnPVejIwL9E/tOBxrys9BIKaAsRgH2xBdwO1PLSoh9aKqRAx9SmOFeCCgNBKs0aEFmABfEO3EYgGQpZSwSGiJI8oNCzApEO3h9BWYJFWv135X1eELgELgK/HluThlF12qbVcrzwcxmSqU6z+Ekg1u8oJGvuaUkisf9vej4mJLkvkTwl7wjp48ScmdK6e7JldacmFTUHx+9HsX2WWuchx+L0ZJnSmseypbWLs2W1OYr+UgQYLYRhGglGbbGXXigSXkbfMVPK+2mmY3cOpoqK4P5SdD2QYFDkWnJtWnfXr92bmOOd4HF6/7xnYSE/Vp+Jrovn8rZM6VByfVjkHLlOUlpDwtv0u5l7y/398+M6Pp9KeCwd"
    base64 .= "Q8v4HP5e7nvSfWvkufh+/D8xz0Dnyf9BvwcdI/eUZ+DZpfn70jPRbzdKRFy+kpqtWbT8ymqv2q9syC+TrkPbxK9BsRUbTVN2QGn9Udmy2lOyJbV/SToPvTNTUv1cpmToO5nSmiWZkur1mc7V2zMl1bsypbV7MiU1jZnS2sZMKX02ZUvrmjKldU3Z0tom3kbSnCmtzYn5istNmZKapkxJdWMWzy/BbTXNdA6tVzcmtL+m2QmdL+e682uaMqXVuD+XKakWwcpJIiU1zdmSWvmsbsqUDMVr433dOQkt07Pl6JO24/l8rYRFnpnu3ZgpqW2Q7x0+I+6nY/j7uGeU8/H7ZUtrm/l/VMvHlNY00TOUVjdn6Vj5fqX43Uj0++O+Bvp/8f9U9tGz7MiU1KzLlNQsznSufitTWj0z6Vx7f6a09sqktLZvgqZ9h/rD45+62IrtP9KyySEjvpRUDm+blA/umHQaXIYZiElJXVXSeXjXpHN116RzXTcWXZdt5cOOSErrjyLB5U413Un0GNyGgst4Pb0mHqP7ymqPJKHj5D4Vsr/DUL52qX7WHk3HdhDB67jr1nWjfXgsfnbUZ6s9mj51n+4vHyL3k2fD6rYouO6+hzwPXV+247N1Hszn4TVwnbaPYNHvRctDeFmP02Pd/1PuXzq80t2DjhvRnZ4FZ9nF3+Wwv3wx/tGKrdiKrdiKrdiKrdiKrdiKrdiKrdiKrdiKrdiKrdiKrdiKrdiKrdiKrdiKrdiKrdiKrdiKrdiKrdiKrdiKrdiKrdj+a1pmH8vFVmzF9hloCPpYiq3Yiu0z1IrAL7ZiK7ZiK7ZiK7ZiK7ZiK7ZiK7ZiK7ZiK7ZiK7ZiK7ZiK7ZiK7ZiK7ZiK7ZiK7ZiK7ZiK7ZiK7ZiK7ZiK7ZiK7ZiK7ZiK7ZiK7ZiK7ZiK7ZiK7ZiK7ZiK7a4/X+M8UFwHohJoAAAAABJRU5ErkJggg=="
    path := A_Temp . "\SSOK-main-v3.ico"
    size := 0
    if !DllCall("Crypt32\CryptStringToBinary", "Str", base64, "UInt", 0, "UInt", 1, "Ptr", 0, "UInt*", size, "Ptr", 0, "Ptr", 0)
        return A_ScriptDir . "\ssok.ico"
    VarSetCapacity(bytes, size, 0)
    if !DllCall("Crypt32\CryptStringToBinary", "Str", base64, "UInt", 0, "UInt", 1, "Ptr", &bytes, "UInt*", size, "Ptr", 0, "Ptr", 0)
        return A_ScriptDir . "\ssok.ico"
    file := FileOpen(path, "w")
    if !IsObject(file)
        return A_ScriptDir . "\ssok.ico"
    file.RawWrite(bytes, size)
    file.Close()
    return path
}