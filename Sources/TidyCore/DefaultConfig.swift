extension Config {
    /// `tidy init`과 설정 앱이 처음 쓰는 기본 설정.
    /// 바탕화면·다운로드의 파일을 ~/Downloads 안의 분류 폴더로 모으고,
    /// 설치파일 폴더에 7일 넘게 있는 dmg·pkg는 휴지통으로 보낸다.
    public static let example = Config(
        folders: ["~/Downloads", "~/Desktop", "~/Downloads/설치파일"],
        rules: [
            Rule(name: "스크린샷", nameRegex: "^(Screenshot|스크린샷|화면 기록)", moveTo: "~/Downloads/스크린샷"),
            Rule(name: "이미지", ext: ["png", "jpg", "jpeg", "heic", "gif", "webp"], moveTo: "~/Downloads/이미지"),
            Rule(name: "문서", ext: ["pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "hwp", "hwpx", "txt", "md"],
                 moveTo: "~/Downloads/문서"),
            Rule(name: "압축파일", ext: ["zip", "7z", "rar", "tar", "gz"], moveTo: "~/Downloads/압축파일"),
            Rule(name: "오래된 설치파일", ext: ["dmg", "pkg"], olderThanDays: 7, action: .trash),
            Rule(name: "설치파일", ext: ["dmg", "pkg"], moveTo: "~/Downloads/설치파일"),
        ],
        settleSeconds: 2
    )
}
