import io, json, struct, subprocess, sys, tempfile, time, wave
from pathlib import Path
base = Path(__file__).resolve().parents[1]
resources = Path(sys.argv[1]) if len(sys.argv)>1 else base/'.build/Skyvoice.app/Contents/Resources'
sys.path.insert(0, str(resources))
from speak import spoken, chunks
assert spoken('Hello **there**.\n```py\nprivate\n```\nEnd') == 'Hello **there**. Code block skipped. End'
assert 'secret' not in spoken('[docs](https://secret) www.secret.com')
assert 'secret' not in spoken('|secret|data|\n'*4)
assert 'private' not in spoken('```\nprivate')
assert ' '.join(chunks('One. Two. Three.', 10))=='One. Two. Three.'
with tempfile.TemporaryDirectory() as scratch:
    scratch = str(Path(scratch).resolve())
    prefix = ['sandbox-exec','-D','SCRATCH='+scratch,'-f',str(resources/'worker.sb'),
              '/opt/homebrew/opt/python@3.12/bin/python3.12','-IB']
    env = dict(TMPDIR=scratch, PATH='/usr/bin:/bin', HOME=scratch)
    subprocess.run(prefix+['-c', '''import socket
try: socket.socket().bind(('127.0.0.1',0))
except PermissionError: pass
else: raise AssertionError("network open")
try: socket.socket().connect(("127.0.0.1", 45678))
except PermissionError: pass
else: raise AssertionError("outbound socket open")'''],check=True,env=env)
    for voice in ['Heart','Emma','Michael']:
        start=time.monotonic()
        p=subprocess.Popen(prefix+[str(resources/'speak.py')],env=env,stdin=subprocess.PIPE,
                           stdout=subprocess.PIPE,stderr=subprocess.DEVNULL)
        p.stdin.write(json.dumps(dict(text='Your notes are ready. '*14,voice=voice)).encode()+b'\n')
        p.stdin.flush()
        frames=0
        while (size:=struct.unpack('>I',p.stdout.read(4))[0]):
            with wave.open(io.BytesIO(p.stdout.read(size))) as stream:
                assert stream.getframerate()==24000 and stream.getnframes()>12000
            if not frames: print(voice,round(time.monotonic()-start,2),'seconds to first WAV')
            frames+=1
            p.stdin.write(b'+\n')
            p.stdin.flush()
        assert frames==2 and p.wait(timeout=5)==0
    assert not list(Path(scratch).rglob('*.wav'))

    # Two consecutive replies must work without restarting the model.
    with subprocess.Popen(prefix+[str(resources/'speak.py'), '--session'],env=env,
                          stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.DEVNULL) as p:
        for text in ('The garden gate is open.', 'The room is quiet.', 'The room is quiet.'):
            start = time.monotonic()
            p.stdin.write(json.dumps(dict(text=text, voice='Heart')).encode()+b'\n')
            p.stdin.flush()
            size = struct.unpack('>I',p.stdout.read(4))[0]
            assert size > 44 and p.stdout.read(size)[:4] == b'RIFF'
            print('Heart session', round(time.monotonic()-start,3), 'seconds')
            p.stdin.write(b'+\n')
            p.stdin.flush()
            assert p.stdout.read(4) == bytes(4)
        p.stdin.close()
        assert p.wait(timeout=5) == 0
