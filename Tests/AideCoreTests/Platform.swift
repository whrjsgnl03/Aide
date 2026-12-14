/// 맥에서만 의미 있는 시험 (유닉스 경로의 /bin/cat·/bin/sleep, 메인 런루프 동작) — 윈도우·리눅스판 1단계에서 OS 별로 다시 짠다.
#if os(macOS)
let isMac = true
#else
let isMac = false
#endif
