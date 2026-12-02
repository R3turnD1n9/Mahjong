#!/usr/bin/env python3
"""
Synthesize natural Japanese character voice lines (.ogg Vorbis, 24kHz mono)
for the 4 new characters (roxy, mio, neco_arc, sakiko) using edge-tts + PyAV.
"""

import asyncio
from pathlib import Path
import tempfile
import av
import edge_tts
import numpy as np
import soundfile as sf

ROOT = Path(__file__).resolve().parent.parent
VOICE_DIR = ROOT / "assets" / "audio" / "voices"

VOICE_SPECS = {
    "roxy": {
        "rate": "-2%",
        "pitch": "+3Hz",
        "eq_treble": 0.96,
        "lines": {
            "riichi": "リーチです。術式は完成しました。",
            "pon": "ポン。いただきます。",
            "chi": "チー。流れを繋ぎます。",
            "kan": "カン！魔力を増幅させますよ！",
            "ron": "ロン！見切りましたよ。",
            "tsumo": "ツモ。魔術の基礎通りですね。",
            "deal_in": "っ……読みを外しましたか！？",
        },
    },
    "mio": {
        "rate": "-4%",
        "pitch": "+1Hz",
        "eq_treble": 1.05,
        "lines": {
            "riichi": "り、リーチっ！緊張してきた…！",
            "pon": "ポン！リズム乱さないでよ！",
            "chi": "チー。これでテンポ通りに！",
            "kan": "カンっ！びっくりしたじゃないか！",
            "ron": "ロン！やった、決められたっ！",
            "tsumo": "ツモっ！ぴったりのリズムだね！",
            "deal_in": "いやああっ！もうお嫁に行けないよぉ！",
        },
    },
    "neco_arc": {
        "rate": "+16%",
        "pitch": "+22Hz",
        "eq_treble": 1.22,
        "lines": {
            "riichi": "ぶれにゅーっ！おまえもネコミミになれ！",
            "pon": "ポンにゃー！それワタシのにゃ！",
            "chi": "チーにゃ！混沌加速だー！",
            "kan": "カンっ！ネコビーム発射準備にゃ！",
            "ron": "ロンにゃはは！引っかかったにゃー！",
            "tsumo": "ツモ！ぶれにゅー大勝利にゃっ！",
            "deal_in": "にゃぎゃああっ！ネコ虐待はダメにゃー！",
        },
    },
    "sakiko": {
        "rate": "-7%",
        "pitch": "-4Hz",
        "eq_treble": 0.92,
        "lines": {
            "riichi": "リーチですわ。残りの点棒、わたくしにくださいませんか？",
            "pon": "ポン。音色はわたくしが調律しますわ。",
            "chi": "チー。序曲はこれからですの。",
            "kan": "カン！舞台の幕をさらに上げなさい！",
            "ron": "ロン。忘れることを恐れずに、散りなさい。",
            "tsumo": "ツモ！これがアヴェ・ムジカの世界ですわ！",
            "deal_in": "っ……わたくしが、このような失態を……！",
        },
    },
}


def decode_and_process(mp3_path: Path, treble_gain: float) -> np.ndarray:
    samples = []
    resampler = av.AudioResampler(format="flt", layout="mono", rate=24000)
    with av.open(str(mp3_path)) as container:
        for frame in container.decode(audio=0):
            for rf in resampler.resample(frame):
                samples.append(rf.to_ndarray()[0])
    for rf in resampler.resample(None):
        samples.append(rf.to_ndarray()[0])
    if not samples:
        return np.zeros(1200, dtype=np.float32)

    audio = np.concatenate(samples).astype(np.float32)

    # Gentle high-frequency air adjustment via first-order difference blend
    if abs(treble_gain - 1.0) > 1e-3 and audio.size > 4:
        hp = np.diff(audio, prepend=audio[0])
        audio = audio + hp * (treble_gain - 1.0) * 0.45

    # Trim leading/trailing silence smoothly
    mag = np.abs(audio)
    active = np.where(mag > 0.012)[0]
    if active.size > 0:
        i0 = max(0, int(active[0]) - 360)
        i1 = min(audio.size, int(active[-1]) + 720)
        audio = audio[i0:i1]

    # Fade edges & peak normalize to -1.5 dBFS (~0.84)
    fade = min(240, audio.size // 6)
    if fade > 0:
        audio[:fade] *= np.linspace(0.0, 1.0, fade, dtype=np.float32)
        audio[-fade:] *= np.linspace(1.0, 0.0, fade, dtype=np.float32)
    peak = float(np.max(np.abs(audio)))
    if peak > 1e-5:
        audio = audio * (0.84 / peak)
    return np.clip(audio, -0.98, 0.98).astype(np.float32)


def encode_ogg(audio: np.ndarray, out_path: Path) -> None:
    out_path.parent.mkdir(parents=True, exist_ok=True)
    sf.write(str(out_path), audio, 24000, format="OGG", subtype="VORBIS")


async def generate_all() -> None:
    with tempfile.TemporaryDirectory() as tmp:
        tmp_dir = Path(tmp)
        for cid, spec in VOICE_SPECS.items():
            built = 0
            for ev, text in spec["lines"].items():
                mp3_p = tmp_dir / f"{cid}_{ev}.mp3"
                ogg_p = VOICE_DIR / cid / f"{ev}.ogg"
                if ogg_p.exists() and ogg_p.stat().st_size > 1024:
                    continue
                for attempt in range(3):
                    try:
                        comm = edge_tts.Communicate(
                            text,
                            voice="ja-JP-NanamiNeural",
                            rate=spec["rate"],
                            pitch=spec["pitch"],
                        )
                        await comm.save(str(mp3_p))
                        audio = decode_and_process(mp3_p, float(spec["eq_treble"]))
                        encode_ogg(audio, ogg_p)
                        built += 1
                        break
                    except Exception as e:
                        if attempt == 2:
                            raise
                        await asyncio.sleep(1.5 * (attempt + 1))
            print(f"[VOICE] Built {built} new clips for {cid}")


if __name__ == "__main__":
    asyncio.run(generate_all())
