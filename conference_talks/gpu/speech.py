"""Speech to text with word times: faster-whisper large-v3-turbo, batched, on the GPU."""
import re
import subprocess
import numpy as np

MODEL = 'large-v3-turbo'
LANG3 = dict(eng='en', deu='de', gsw='de', nld='nl', fra='fr', spa='es', ita='it', por='pt', rus='ru', pol='pl')
_m = None


def model():
    global _m
    if _m is None:
        from faster_whisper import BatchedInferencePipeline, WhisperModel
        w = WhisperModel(MODEL, device='cuda', compute_type='float16')
        _m = w, BatchedInferencePipeline(w)
    return _m


def decode(path):
    """First audio stream as 16 kHz mono; None if the file has no audio."""
    n = subprocess.run(['ffprobe', '-v', 'error', '-select_streams', 'a', '-show_entries', 'stream=index', '-of', 'csv=p=0', path],
                       capture_output=True, text=True, check=True).stdout.strip()
    if not n:
        return None
    p = subprocess.run(['ffmpeg', '-v', 'error', '-nostdin', '-i', path, '-map', '0:a:0', '-vn', '-ac', '1', '-ar', '16000',
                        '-f', 's16le', '-'], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, check=True)
    return np.frombuffer(p.stdout, np.int16).astype(np.float32) / 32768


def sentences(words, max_gap=1.0, max_chars=240):
    """Whisper's batched segments are up to 30 s long; cut them at sentence ends and pauses."""
    out, cur = [], []
    def flush():
        if cur:
            text = ''.join(w[2] for w in cur).strip()
            if text:
                out.append(dict(start=cur[0][0], end=cur[-1][1], text=text, words=[w[2].strip() for w in cur],
                                word_start=[w[0] for w in cur], word_end=[w[1] for w in cur], probability=[w[3] for w in cur]))
            cur.clear()
    for w in words:
        if cur and (w[0] - cur[-1][1] > max_gap or sum(len(x[2]) for x in cur) > max_chars):
            flush()
        cur.append(w)
        if re.search(r'[.!?…]["”»)]?$', w[2]) and not re.search(r'(^|\s)(\w|\d+|z\.B|d\.h|Dr|Mr|Ms|Mrs|Prof|e\.g|i\.e|vs|etc|bzw|ca|Nr)\.$', w[2]):
            flush()
    flush()
    return out


def transcribe(audio, stated):
    """stated is the language from the metadata (ISO 639-3) or ''. What is heard wins when it is clear."""
    w, p = model()
    heard, prob, _ = w.detect_language(audio, vad_filter=True, language_detection_segments=6, language_detection_threshold=0.95)
    s = LANG3.get(stated, '')
    lang = heard if prob >= 0.8 or not s else s
    seg, info = p.transcribe(audio, language=lang, batch_size=16, beam_size=5, word_timestamps=True, vad_filter=True)
    words = [(round(x.start, 2), round(x.end, 2), x.word, round(x.probability, 3)) for g in seg for x in (g.words or [])]
    return dict(language=lang, heard=heard, heard_probability=round(prob, 3), speech_seconds=round(info.duration_after_vad, 1), sentences=sentences(words))
