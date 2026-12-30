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
    Gui, SSOKSettings:Add, Text, x20 y+10 w400, · CDP 선택 시 바탕화면에 [SSOK]와 [SSOK 업무 브라우저] 아이콘이 자동 생성됩니다.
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
    ssokTarget := FileExist(A_ScriptDir . "\ssok.exe") ? A_ScriptDir . "\ssok.exe" : A_ScriptDir . "\ssok.ahk"
    icoPath := FileExist(A_ScriptDir . "\ssok.ico") ? A_ScriptDir . "\ssok.ico" : ""
    try
    {
        ws := ComObjCreate("WScript.Shell")
        sc1 := ws.CreateShortcut(A_Desktop . "\SSOK.lnk")
        sc1.TargetPath := ssokTarget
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
            sc2.IconLocation := icoPath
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
    SSOK_AdminCalendar_PrintMonth(SSOK_AdminCalSelectedDate, A_GuiControl = "급식")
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