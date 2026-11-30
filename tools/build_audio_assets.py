#!/usr/bin/env python3
"""
Build M2.5 audio assets for Neon Mahjong Parlor:
  1. Calm & Dynamic CC0 OpenGameArt BGM loops under assets/audio/bgm/*.ogg:
       - bgm_title.ogg  (Chill Lofi Inspired Loop Edit, CC0 — relaxed lobby)
       - bgm_match.ogg  (Funky Hip-Hop Lofi Jam CVP701Jam_0, CC0 — calm early/mid match)
       - bgm_riichi.ogg (Juhani Junkala Level 2, CC0 — intense climax: Riichi / <=20 tiles / All-Last)
  2. Natural feminine Japanese anime character voices (ZERO destructive sox pitch-shifting!)
     under assets/audio/voices/<char_id>/<event>.ogg.
"""

import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BGM_DIR = ROOT / "assets" / "audio" / "bgm"
VOICE_DIR = ROOT / "assets" / "audio" / "voices"

CALM_MATCH_URL = "https://opengameart.org/sites/default/files/CVP701Jam_0.ogg"

# Strictly natural feminine range in ja-JP-NanamiNeural (NO destructive sox pitch shifting!)
VOICE_SPECS = {
    "tsumugi": {
        "rate": "+6%",
        "pitch": "+4Hz",
        "eq": ["treble", "+1", "4500"],
        "lines": {
            "riichi": "リーチ！勝負だよっ！",
            "pon": "ポン！",
            "chi": "チー！",
            "kan": "カン！ドラ乗れー！",
            "ron": "ロン！その牌、待ってたよ！",
            "tsumo": "ツモ！やったねっ！",
            "deal_in": "うわっ、放銃しちゃった！",
        },
    },
    "rin": {
        "rate": "-3%",
        "pitch": "-3Hz",
        "eq": ["highpass", "110", "treble", "+1.5", "4000", "bass", "-1.5", "220"],
        "lines": {
            "riichi": "リーチ。期待値は十分よ。",
            "pon": "ポン。",
            "chi": "チー。",
            "kan": "カン。",
            "ron": "ロン。計算通りね。",
            "tsumo": "ツモ。決着よ。",
            "deal_in": "読みを外したか。",
        },
    },
    "momo": {
        "rate": "+10%",
        "pitch": "+9Hz",
        "eq": ["treble", "+2.0", "5000", "bass", "-1.0", "200"],
        "lines": {
            "riichi": "リーチっ！逃げられないよー！",
            "pon": "ポン！いただきっ！",
            "chi": "チー！どんどん行くよ！",
            "kan": "カン！ボーナスちょうだい！",
            "ron": "ロン！つかまえたっ！",
            "tsumo": "ツモ！ノリノリだよー！",
            "deal_in": "えぇぇっ！？うそでしょー！",
        },
    },
    "yoi": {
        "rate": "-9%",
        "pitch": "-6Hz",
        "eq": ["bass", "+2.0", "260", "treble", "-1.5", "5500"],
        "lines": {
            "riichi": "リーチ。夜はこれからよ。",
            "pon": "ポン。",
            "chi": "チー。",
            "kan": "カン。もう少し熱くしましょう。",
            "ron": "ロン。ご馳走様。",
            "tsumo": "ツモ。今宵の幕引きね。",
            "deal_in": "あら、驚かせてくれるわね。",
        },
    },
}


def run(cmd):
    subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def update_calm_match_bgm():
    BGM_DIR.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        raw_p = Path(tmp) / "cvp701.ogg"
        run(["curl", "-sL", CALM_MATCH_URL, "-o", str(raw_p)])
        out_p = BGM_DIR / "bgm_match.ogg"
        run([
            "ffmpeg", "-y", "-i", str(raw_p),
            "-af", "loudnorm=I=-19:TP=-2:LRA=9",
            "-c:a", "libvorbis", "-q:a", "4",
            str(out_p),
        ])
        print("  [BGM] Installed calm CC0 match track -> bgm_match.ogg")


def rebuild_voices(target_chars):
    with tempfile.TemporaryDirectory() as tmp:
        tmp_dir = Path(tmp)
        for cid in target_chars:
            spec = VOICE_SPECS[cid]
            out_dir = VOICE_DIR / cid
            out_dir.mkdir(parents=True, exist_ok=True)
            for ev, text in spec["lines"].items():
                mp3_p = tmp_dir / f"{cid}_{ev}.mp3"
                wav_p = tmp_dir / f"{cid}_{ev}.wav"
                clean_p = tmp_dir / f"{cid}_{ev}_clean.wav"
                ogg_p = out_dir / f"{ev}.ogg"

                run([
                    "uvx", "--from", "edge-tts", "edge-tts",
                    "--voice", "ja-JP-NanamiNeural",
                    f"--rate={spec['rate']}",
                    f"--pitch={spec['pitch']}",
                    "--text", text,
                    "--write-media", str(mp3_p),
                ])
                run(["ffmpeg", "-y", "-i", str(mp3_p), "-ar", "24000", "-ac", "1", str(wav_p)])
                # Gentle EQ + silence trim + loudness norm ONLY (zero pitch distortion!)
                run([
                    "sox", str(wav_p), str(clean_p),
                    *spec["eq"],
                    "silence", "1", "0.02", "0.5%", "reverse", "silence", "1", "0.02", "0.5%", "reverse",
                    "norm", "-1.5",
                ])
                run([
                    "ffmpeg", "-y", "-i", str(clean_p),
                    "-c:a", "libvorbis", "-q:a", "4",
                    str(ogg_p),
                ])
            print(f"  [VOICE] Rebuilt 7 natural feminine clips for {cid}")


def main():
    print("Upgrading calm match BGM & natural feminine character voices...")
    update_calm_match_bgm()
    # Keep tsumugi (already natural & liked by user), rebuild rin / momo / yoi!
    rebuild_voices(["rin", "momo", "yoi"])
    print("Done!")


if __name__ == "__main__":
    main()
