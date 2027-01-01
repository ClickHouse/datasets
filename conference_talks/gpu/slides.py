"""On-screen text of one video: keyframes, a change filter, OCR, and grouping into slides.

Only keyframes are decoded (one every 5 to 10 seconds in these archives), by dropping the other
packets before the decoder: -skip_frame nokey is ignored for VP9. AVI has no timestamps, hence genpts. OCR runs on a keyframe only when
the picture changed somewhere other than in regions that move all the time, such as the speaker."""
import difflib, os, re, subprocess, sys, tempfile, time
import cv2
import numpy as np

W, H = 1920, 1080
MIN_CONFIDENCE = 0.6
_engine = None


def engine():
    global _engine
    if _engine is None:
        import torch
        from rapidocr import EngineType, ModelType, OCRVersion, RapidOCR
        cv2.setNumThreads(1)
        torch.set_num_threads(1)
        torch.cuda.set_per_process_memory_fraction(0.15)
        _engine = RapidOCR(params={                  # PP-OCRv6 small: one alphabet for all European languages
            'Global.use_cls': False, 'Global.log_level': 'error', 'EngineConfig.torch.use_cuda': True,
            'Det.engine_type': EngineType.TORCH, 'Det.ocr_version': OCRVersion.PPOCRV6, 'Det.model_type': ModelType.SMALL,
            'Rec.engine_type': EngineType.TORCH, 'Rec.ocr_version': OCRVersion.PPOCRV6, 'Rec.model_type': ModelType.SMALL,
            'Rec.rec_batch_num': 16})
    return _engine


def keyframes(path):
    """Yields (seconds, BGR image fitted into 1920x1080)."""
    with tempfile.TemporaryFile() as err:
        a = subprocess.Popen(['ffmpeg', '-v', 'error', '-nostdin', '-fflags', '+genpts', '-i', path, '-map', '0:v:0', '-c', 'copy', '-copyts',
                              '-bsf:v', "noise=drop='not(key)'", '-f', 'nut', '-'], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        b = subprocess.Popen(['ffmpeg', '-hide_banner', '-nostdin', '-threads', '1', '-copyts', '-f', 'nut', '-i', '-', '-vf',
                              f'scale={W}:{H}:force_original_aspect_ratio=decrease,pad={W}:{H}:(ow-iw)/2:(oh-ih)/2,showinfo',
                              '-fps_mode', 'passthrough', '-pix_fmt', 'bgr24', '-f', 'rawvideo', '-'],
                             stdin=a.stdout, stdout=subprocess.PIPE, stderr=err, bufsize=1 << 23)
        a.stdout.close()
        n, pos, buf, times, i = W * H * 3, 0, '', [], 0
        while len(raw := b.stdout.read(n)) == n:
            while len(times) <= i:               # showinfo logs a frame before it is written
                size = os.fstat(err.fileno()).st_size
                buf = os.pread(err.fileno(), size - pos, pos).decode('utf8', 'replace')
                cut = buf.rfind('\n') + 1
                found = re.findall(r'\bn: *\d+ pts: *\S+ pts_time:(\S+)', buf[:cut])
                pos += len(buf[:cut].encode('utf8', 'replace'))
                times += found
                if not found:
                    time.sleep(0.01)
            yield float(times[i]), np.frombuffer(raw, np.uint8).reshape(H, W, 3)
            i += 1
        if b.wait() or a.wait():
            raise RuntimeError(f'ffmpeg failed: {a.returncode} {b.returncode}')


def blocks(img):
    g = cv2.resize(cv2.cvtColor(img, cv2.COLOR_BGR2GRAY), (960, 540), interpolation=cv2.INTER_AREA)[:512].astype(np.float32)
    b = g.reshape(16, 32, 30, 32).transpose(0, 2, 1, 3).reshape(480, -1)
    m = b.mean(1, keepdims=True)
    return b - m, b.std(1) + 1e-3, m[:, 0]


def changed(a, b):
    ncc = (a[0] * b[0]).mean(1) / (a[1] * b[1])
    return ((np.maximum(a[1], b[1]) > 8) & (ncc < 0.8)) | (np.abs(a[2] - b[2]) > 25)


def ocr(img):
    r = engine()(img)
    if r.txts is None:
        return [], [], []
    keep = [(t, s, b) for t, s, b in zip(r.txts, r.scores, r.boxes) if s >= MIN_CONFIDENCE and t.strip()]
    return ([t for t, _, _ in keep], [round(float(s), 3) for _, s, _ in keep],
            [[int(b[:, 0].min()), int(b[:, 1].min()), int(b[:, 0].max()), int(b[:, 1].max())] for _, _, b in keep])


def slides(path, need=4, gap=60):
    """List of {start, end, lines, confidence, boxes}; end is the last keyframe that still showed it."""
    out, prev, ref, busy, last, stats = [], None, None, np.zeros(480), -1e9, [0, 0]
    for t, img in keyframes(path):
        stats[0] += 1
        b = blocks(img)
        take = ref is None or t - last >= gap or (changed(ref, b) & (busy < 0.3)).sum() >= need
        if prev is not None:
            busy = 0.8 * busy + 0.2 * changed(prev, b)
        prev = b
        if take:
            ref, last = b, t
            stats[1] += 1
            lines, conf, boxes = ocr(img)
            text = '\n'.join(lines)
            if out and difflib.SequenceMatcher(None, '\n'.join(out[-1]['lines']), text, autojunk=False).ratio() >= 0.9:
                if sum(conf) > sum(out[-1]['confidence']):   # the better reading of the same slide
                    out[-1].update(lines=lines, confidence=conf, boxes=boxes)
            else:
                out.append(dict(start=round(t, 2), end=0, lines=lines, confidence=conf, boxes=boxes))
        out[-1]['end'] = round(t, 2)
    import torch
    torch.cuda.empty_cache()
    return [s for s in out if s['lines']], stats


if __name__ == '__main__':
    t = time.time()
    s, st = slides(sys.argv[1])
    print(sys.argv[1], 'keyframes %d, OCRed %d, slides %d, %.0f s' % (*st, len(s), time.time() - t))
    for x in s[:: max(1, len(s) // 6)]:
        print('  %.0f-%.0f %s' % (x['start'], x['end'], ' | '.join(x['lines'])[:170]))
