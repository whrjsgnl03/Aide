"""Aide 로컬 TTS 도우미 (Supertonic 3).

한 번 켜 두고 stdin 으로 JSON 줄을 받아 wav 파일을 만든다.
  입력:  {"id": 1, "text": "안녕하세요", "voice": "F1", "steps": 8}
  출력:  {"id": 1, "path": "/tmp/....wav", "ms": 42}   또는 {"id": 1, "error": "..."}
처음 켜질 때 {"ready": true, "voices": [...]} 한 줄을 낸다.
"""
import json
import os
import sys
import tempfile
import time

def main():
    from supertonic import TTS
    tts = TTS()  # supertonic-3, 처음엔 Hugging Face 에서 모델을 받는다
    styles = {}
    out_dir = tempfile.mkdtemp(prefix="aide-tts-")
    # 첫 문장 지연을 없애려고 한 번 미리 돌려 본다 (목소리 준비·첫 실행 비용)
    try:
        warm_voice = os.environ.get("AIDE_TTS_VOICE", "F1")
        styles[warm_voice] = tts.get_voice_style(warm_voice)
        tts.synthesize("준비됐어요.", voice_style=styles[warm_voice], lang="ko")
    except Exception:  # noqa: BLE001
        pass
    print(json.dumps({"ready": True, "voices": tts.voice_style_names}), flush=True)
    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue
        req = {}
        try:
            req = json.loads(line)
            voice = req.get("voice", "F1")
            if voice not in styles:
                styles[voice] = tts.get_voice_style(voice)
            t = time.time()
            wav, _ = tts.synthesize(req["text"], voice_style=styles[voice],
                                    total_steps=int(req.get("steps", 8)), lang="ko")
            path = os.path.join(out_dir, f"{req.get('id', 0)}.wav")
            tts.save_audio(wav, path)
            print(json.dumps({"id": req.get("id"), "path": path, "ms": int((time.time() - t) * 1000)}), flush=True)
        except Exception as e:  # noqa: BLE001 — 한 문장 실패가 도우미 전체를 죽이지 않게
            print(json.dumps({"id": req.get("id"), "error": str(e)[:300]}), flush=True)

if __name__ == "__main__":
    main()
