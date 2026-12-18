"""Public-data-only P-256 verification and host approval protocol."""
import base64
import hashlib
import http.client
import json
import os
import re
from pathlib import Path
import secrets
import threading
import time
from urllib.parse import urlsplit

P = 0xffffffff00000001000000000000000000000000ffffffffffffffffffffffff
N = 0xffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551
B = 0x5ac635d8aa3a93e7b3ebbd55769886bc651d06b0cc53b0f63bce3c3e27d2604b
G = (0x6b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296,
     0x4fe342e2fe1a7f9b8ee7eb4a7c0f9e162bce33576b315ececbb6406837bf51f5)
FIELDS = 'id host agent title body expires_at'.split()


def add(a, b):
    if a is None or b is None:
        return b or a
    x, y = a
    u, v = b
    if x == u:
        if (y + v) % P == 0:
            return None
        slope = (3*x*x - 3) * pow(2*y, -1, P)
    else:
        slope = (v-y) * pow(u-x, -1, P)
    z = (slope*slope - x - u) % P
    return z, (slope*(x-z)-y) % P


def mul(k, point):
    result = None
    while k:
        if k & 1:
            result = add(result, point)
        point = add(point, point)
        k >>= 1
    return result


def integer(data):
    return int.from_bytes(data, 'big')


def verify(key, message, signature):
    try:
        q, sig = (base64.b64decode(s, validate=True) for s in (key, signature))
        if len(q) != 65 or q[0] != 4 or len(sig) != 64:
            return False
        x, y = integer(q[1:33]), integer(q[33:])
        r, s = integer(sig[:32]), integer(sig[32:])
        if x >= P or y >= P or (y*y - x**3 + 3*x - B) % P:
            return False
        if not (0 < r < N and 0 < s <= N//2):
            return False
        w = pow(s, -1, N)
        z = integer(hashlib.sha256(message).digest())
        point = add(mul(z*w % N, G), mul(r*w % N, (x, y)))
        return point is not None and point[0] % N == r
    except (ValueError, TypeError):
        return False


def frame(value):
    data = str(value).encode()
    return len(data).to_bytes(4, 'big') + data


def digest(req):
    return hashlib.sha256(b''.join(frame(req[k]) for k in FIELDS)).digest()


def message(req, decision):
    return b'godkjenn/v1\0' + frame(req['id']) + frame(decision) + digest(req)


def visible(text, keep=''):
    """Make every character show up: the requester writes this text, the owner
    approves what they see. Controls, bidi overrides, zero-width and unpaired
    surrogate characters are escaped; a newline becomes a visible mark."""
    return ''.join(
        c if c in keep or c.isprintable() else '␤' if c == '\n' else '\\u{%x}' % ord(c)
        for c in str(text))


def fit(req):
    # Match Go encoding/json, including HTML escaping, with conservative APS
    # overhead. Never truncate: a cut-off request would hide what is approved.
    raw = json.dumps([req, req['title'], req['body']], ensure_ascii=False)
    for c in '<>&\u2028\u2029':
        raw = raw.replace(c, 'x'*6)
    if len(raw.encode()) > 3850:
        raise ValueError('request too large to show in a notification')


def request(config, agent, title, body, timeout):
    """Run the exchange under one overall deadline. Socket timeouts only bound
    single reads, so a slow broker could otherwise hold the caller forever."""
    box = {}

    def run():
        try:
            box['result'] = exchange(config, agent, title, body, timeout)
        except Exception as error:  # noqa: BLE001
            box['error'] = error

    worker = threading.Thread(target=run, daemon=True)
    worker.start()
    worker.join(timeout + 2)
    if 'error' in box:
        raise box['error']
    return box.get('result', 'timeout')


def exchange(config, agent, title, body, timeout):
    url = urlsplit(config['url'])
    client = http.client.HTTPSConnection
    if url.scheme == 'http' and url.hostname in ('localhost', '127.0.0.1', '::1'):
        client = http.client.HTTPConnection
    elif url.scheme != 'https':
        raise ValueError('HTTPS required')
    port = url.port or (443 if url.scheme == 'https' else 80)
    token = Path(config['hostTokenFile']).read_text().strip()
    deadline = time.monotonic() + timeout
    body = re.sub(r'\n{3,}', '\n\n', visible(body, keep='\n')).strip('\n')
    req = dict(id=secrets.token_hex(16), host=visible(config['hostname']), agent=visible(agent),
               title=visible(title), body=body, expires_at=int(time.time()+timeout))
    fit(req)
    path = url.path.rstrip('/') + '/v1/requests'
    headers = {'Authorization': 'Bearer '+token, 'Content-Type': 'application/json'}
    waiting = False
    while time.monotonic() < deadline and time.time() < req['expires_at']:
        started = time.monotonic()
        conn = client(url.hostname, port, timeout=max(.1, min(30, deadline-started)))
        try:
            if waiting:
                conn.request('GET', path+'/'+req['id']+'/wait', headers=headers)
            else:
                conn.request('POST', path, json.dumps(req, ensure_ascii=False).encode(), headers)
            res = conn.getresponse()
            if not waiting:
                if res.status != 201:
                    raise RuntimeError('broker HTTP '+str(res.status))
                waiting = True
                continue
            if res.status == 410:
                return 'timeout'
            if res.status == 200:
                try:
                    answer = json.loads(res.read(1025))
                    choice = answer['decision']
                    if choice not in ('approve', 'deny') or not verify(
                            config['publicKey'].strip(), message(req, choice), answer['signature']):
                        return 'deny'
                except (ValueError, TypeError, KeyError, AttributeError):
                    return 'deny'
                if time.monotonic() >= deadline or time.time() >= req['expires_at']:
                    return 'timeout'
                return choice
            if res.status != 204 and res.status < 500:
                raise RuntimeError('broker HTTP '+str(res.status))
        except (OSError, http.client.HTTPException):
            # Broker restarts and proxy hiccups while waiting are retried until
            # the deadline; a failed create is an error.
            if not waiting:
                raise
        finally:
            conn.close()
        # Pace retries and brokers that answer the long poll immediately.
        if time.monotonic() - started < 1:
            time.sleep(max(0, min(1, deadline-time.monotonic())))
    return 'timeout'


def ask_phone(config, agent, command, cwd):
    try:
        user = os.getenv('PAM_RUSER') or os.getenv('PAM_USER') or '?'
        return request(config, agent, f"sudo on {config['hostname']} ({agent})",
                       f"{visible(command)}\n\nuser: {visible(user)}\ncwd: {visible(cwd)}",
                       config['timeout'])
    except Exception:
        return 'deny'
