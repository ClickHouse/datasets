"""Transcribes the talks of a job list. usage: worker.py <jobs.jsonl> <work dir>

Each talk is downloaded, read for speech (GPU) and on-screen text (CPU) at the same time, and written
as <work dir>/out/<id>.json.gz in one rename, so the output files are the ledger: kill it and rerun it
at any point. Failures go to err/<id>.json and are retried by the next run."""
import concurrent.futures as cf, gzip, json, multiprocessing as mp, os, subprocess, sys, threading, time, urllib.parse, urllib.request
UA = 'talk-transcripts/1.0'
SLIDE_PROCS = int(os.environ.get('SLIDE_PROCS', 3))
SPEECH_PROCS = int(os.environ.get('SPEECH_PROCS', 2))
DOWNLOADS = int(os.environ.get('DOWNLOADS', 4))
STALL = int(os.environ.get('STALL', 2700))        # seconds
AHEAD = int(os.environ.get('AHEAD', 30))          # talks on disk at once


def quoted(url):
    return urllib.parse.quote(url, safe="%/:?&=+,;@~!$'()*#")     # old files have spaces and umlauts in their names


def fetch(url, dest):
    subprocess.run(['curl', '-sSfL', '-A', UA, '--retry', '4', '--retry-all-errors', '--retry-delay', '5', '--connect-timeout', '20',
                    '--speed-limit', '20000', '--speed-time', '60', '-o', dest, '--', quoted(url)], check=True, capture_output=True, text=True)


def probe(path):
    r = json.loads(subprocess.run(['ffprobe', '-v', 'error', '-show_format', '-show_streams', '-of', 'json', path], capture_output=True, text=True, check=True).stdout)
    v = next((s for s in r['streams'] if s['codec_type'] == 'video' and not s.get('disposition', {}).get('attached_pic')), None)
    return dict(duration=float(r['format'].get('duration') or 0), tags=r['format'].get('tags', {}),
                video=v and dict(codec=v['codec_name'], width=v['width'], height=v['height']))


def slides_job(path):
    import slides
    t = time.time()
    s, (frames, read) = slides.slides(path)
    return dict(slides=s, keyframes=frames, frames_read=read, seconds=round(time.time() - t, 1))


def speech_init():
    import speech
    speech.model()


def decode_job(path, dest):
    """Audio as raw 16 kHz mono next to the media, on a CPU worker, so that the GPU worker never waits for ffmpeg."""
    import speech
    a = speech.decode(path)
    if a is None or len(a) < 16000:
        return False
    a.tofile(dest)
    return True


def speech_job(pcm, lang):
    import numpy as np
    import speech
    t = time.time()
    return speech.transcribe(np.fromfile(pcm, np.float32), lang) | dict(seconds=round(time.time() - t, 1))


def main():
    jobs, root = [json.loads(l) for l in open(sys.argv[1])], sys.argv[2]
    for d in ('out', 'err', 'media'):
        os.makedirs(f'{root}/{d}', exist_ok=True)
    done = {f[:-8] for f in os.listdir(f'{root}/out') if f.endswith('.json.gz')}
    # Talks that were in work when a worker process died: last, and after five times not at all, so that one
    # that crashes ffmpeg or the GPU cannot stop the others.
    crash_file = f'{root}/crashes.json'
    crashes = json.load(open(crash_file)) if os.path.exists(crash_file) else {}
    todo = sorted((j for j in jobs if j['id'] not in done and crashes.get(j['id'], 0) < 5), key=lambda j: crashes.get(j['id'], 0))
    active = set()
    print(f'{len(jobs)} jobs, {len(todo)} to do', flush=True)
    room, lock, st = threading.Semaphore(AHEAD), threading.Lock(), dict(ok=0, bad=0, row=0, hours=0.0, t=time.time())
    ctx = mp.get_context('spawn')
    def watchdog():                                # a hung GPU or a dead pool: let systemd start over
        seen, since = -1, time.time()
        while True:
            time.sleep(30)
            if st['ok'] != seen:
                seen, since = st['ok'], time.time()
            elif time.time() - since > STALL:
                print(f'no talk finished in {STALL} s, exiting', flush=True)
                os._exit(4)
    threading.Thread(target=watchdog, daemon=True).start()
    with cf.ProcessPoolExecutor(SLIDE_PROCS, ctx) as cpu, cf.ProcessPoolExecutor(SPEECH_PROCS, ctx, speech_init) as gpu, \
            cf.ProcessPoolExecutor(3, ctx) as dec, \
            cf.ThreadPoolExecutor(DOWNLOADS) as net, cf.ThreadPoolExecutor(AHEAD) as wait:
        def get(j):
            base = f"{root}/media/{j['id']}"
            try:
                subs = []
                for s in j.get('subtitles', []):
                    try:
                        q = urllib.request.Request(quoted(s['url']), headers={'User-Agent': UA})
                        subs.append(s | dict(body=urllib.request.urlopen(q, timeout=60).read().decode('utf8', 'replace')))
                    except Exception as e:
                        subs.append(s | dict(error=repr(e)))
                if j.get('video'):
                    for u in [j['video'], *j.get('other_videos', [])]:   # some listed files are gone
                        try:
                            fetch(u, base + '.v')
                            break
                        except subprocess.CalledProcessError as e:
                            first = e if u == j['video'] else first
                    else:
                        raise first
                    j['video'] = u
                if j.get('audio') and j['audio'] != j.get('video'):
                    fetch(j['audio'], base + '.a')
                wait.submit(finish, j, base, subs)
            except Exception as e:
                end(j, base, e)
        def finish(j, base, subs):
            try:
                active.add(j['id'])
                v = base + '.v' if os.path.exists(base + '.v') else None
                a = base + '.a' if os.path.exists(base + '.a') else v
                info = probe(v or a)
                fs = cpu.submit(slides_job, v) if v and info['video'] else None
                heard = dec.submit(decode_job, a, base + '.pcm').result()
                fa = gpu.submit(speech_job, base + '.pcm', j.get('language', '')) if heard else None
                r = dict(job=j, media=info, speech=fa and fa.result(), screen=fs and fs.result(), subtitles=subs,
                         model='faster-whisper ' + 'large-v3-turbo', ocr='RapidOCR PP-OCRv6 small', finished=int(time.time()))
                tmp = f"{root}/out/.{j['id']}.tmp"
                with gzip.open(tmp, 'wt', encoding='utf8') as f:
                    json.dump(r, f, ensure_ascii=False)
                os.rename(tmp, f"{root}/out/{j['id']}.json.gz")
                end(j, base, None, info['duration'])
            except Exception as e:
                end(j, base, e)
        def end(j, base, e, dur=0):
            if isinstance(e, cf.BrokenExecutor):     # every later job would fail as well: start over
                with lock:
                    for i in active:
                        crashes[i] = crashes.get(i, 0) + 1
                    json.dump(crashes, open(crash_file, 'w'))
                    print('a worker process died, restarting; in work:', *sorted(active), flush=True)
                    os._exit(6)
            active.discard(j['id'])
            for x in ('.v', '.a', '.pcm'):
                if os.path.exists(base + x):
                    os.unlink(base + x)
            p = f"{root}/err/{j['id']}.json"
            with lock:
                if e is None:
                    st['ok'] += 1; st['row'] = 0; st['hours'] += dur / 3600
                    if os.path.exists(p): os.unlink(p)
                else:
                    st['bad'] += 1; st['row'] += 1
                    msg = (getattr(e, 'stderr', '') or '') + repr(e)
                    json.dump(dict(job=j, error=str(msg)[-800:]), open(p, 'w'))
                    print('FAILED', j['id'], str(msg)[-200:].replace('\n', ' '), flush=True)
                    if st['row'] >= 25:          # a source that refuses, or a bug: do not burn the queue
                        print('25 failures in a row, stopping', flush=True); os._exit(3)
                h = (time.time() - st['t']) / 3600
                print(f"{st['ok']} ok {st['bad']} failed, {st['hours']:.1f} h of talks in {h:.2f} h = {st['hours']/h:.0f}x  {j['id']}", flush=True)
            room.release()
        for j in todo:
            room.acquire()
            net.submit(get, j)
        net.shutdown(wait=True); wait.shutdown(wait=True)
    print('FINISHED', st['ok'], 'ok', st['bad'], 'failed', flush=True)
    if st['bad'] and st['ok']:                     # another pass over the failures, for as long as one gains something
        sys.exit(5)


if __name__ == '__main__':
    main()
