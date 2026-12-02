"""Decompile Godot 4.3/4.4 binary-token GDScript (.gdc, tokenizer v100) back to source."""
import struct, subprocess, sys, math

TYPES = """EMPTY ANNOTATION IDENTIFIER LITERAL LESS LESS_EQUAL GREATER GREATER_EQUAL EQUAL_EQUAL BANG_EQUAL
AND OR NOT AMPERSAND_AMPERSAND PIPE_PIPE BANG AMPERSAND PIPE TILDE CARET LESS_LESS GREATER_GREATER
PLUS MINUS STAR STAR_STAR SLASH PERCENT EQUAL PLUS_EQUAL MINUS_EQUAL STAR_EQUAL STAR_STAR_EQUAL SLASH_EQUAL
PERCENT_EQUAL LESS_LESS_EQUAL GREATER_GREATER_EQUAL AMPERSAND_EQUAL PIPE_EQUAL CARET_EQUAL
IF ELIF ELSE FOR WHILE BREAK CONTINUE PASS RETURN MATCH WHEN
AS ASSERT AWAIT BREAKPOINT CLASS CLASS_NAME CONST ENUM EXTENDS FUNC IN IS NAMESPACE PRELOAD SELF SIGNAL STATIC
SUPER TRAIT VAR VOID YIELD
BRACKET_OPEN BRACKET_CLOSE BRACE_OPEN BRACE_CLOSE PARENTHESIS_OPEN PARENTHESIS_CLOSE COMMA SEMICOLON PERIOD
PERIOD_PERIOD COLON DOLLAR FORWARD_ARROW UNDERSCORE NEWLINE INDENT DEDENT CONST_PI CONST_TAU CONST_INF CONST_NAN
VCS_CONFLICT_MARKER BACKTICK QUESTION_MARK ERROR TK_EOF""".split()

TEXT = {
    'LESS': '<', 'LESS_EQUAL': '<=', 'GREATER': '>', 'GREATER_EQUAL': '>=', 'EQUAL_EQUAL': '==', 'BANG_EQUAL': '!=',
    'AND': 'and', 'OR': 'or', 'NOT': 'not', 'AMPERSAND_AMPERSAND': '&&', 'PIPE_PIPE': '||', 'BANG': '!',
    'AMPERSAND': '&', 'PIPE': '|', 'TILDE': '~', 'CARET': '^', 'LESS_LESS': '<<', 'GREATER_GREATER': '>>',
    'PLUS': '+', 'MINUS': '-', 'STAR': '*', 'STAR_STAR': '**', 'SLASH': '/', 'PERCENT': '%',
    'EQUAL': '=', 'PLUS_EQUAL': '+=', 'MINUS_EQUAL': '-=', 'STAR_EQUAL': '*=', 'STAR_STAR_EQUAL': '**=',
    'SLASH_EQUAL': '/=', 'PERCENT_EQUAL': '%=', 'LESS_LESS_EQUAL': '<<=', 'GREATER_GREATER_EQUAL': '>>=',
    'AMPERSAND_EQUAL': '&=', 'PIPE_EQUAL': '|=', 'CARET_EQUAL': '^=',
    'BRACKET_OPEN': '[', 'BRACKET_CLOSE': ']', 'BRACE_OPEN': '{', 'BRACE_CLOSE': '}',
    'PARENTHESIS_OPEN': '(', 'PARENTHESIS_CLOSE': ')', 'COMMA': ',', 'SEMICOLON': ';', 'PERIOD': '.',
    'PERIOD_PERIOD': '..', 'COLON': ':', 'DOLLAR': '$', 'FORWARD_ARROW': '->', 'UNDERSCORE': '_',
    'CONST_PI': 'PI', 'CONST_TAU': 'TAU', 'CONST_INF': 'INF', 'CONST_NAN': 'NAN', 'QUESTION_MARK': '?',
    'BACKTICK': '`', 'CLASS_NAME': 'class_name',
}
for k in ['IF', 'ELIF', 'ELSE', 'FOR', 'WHILE', 'BREAK', 'CONTINUE', 'PASS', 'RETURN', 'MATCH', 'WHEN', 'AS', 'ASSERT',
          'AWAIT', 'BREAKPOINT', 'CLASS', 'CONST', 'ENUM', 'EXTENDS', 'FUNC', 'IN', 'IS', 'NAMESPACE', 'PRELOAD', 'SELF',
          'SIGNAL', 'STATIC', 'SUPER', 'TRAIT', 'VAR', 'VOID', 'YIELD']:
    TEXT[k] = k.lower()


def u32(b, o):
    return struct.unpack_from('<I', b, o)[0]


def dstr(b, o):
    n = u32(b, o)
    s = b[o + 4:o + 4 + n].decode('utf-8')
    pad = (4 - n % 4) % 4
    return s, 4 + n + pad


def fmt_float(f):
    if math.isinf(f):
        return 'INF' if f > 0 else '-INF'
    if math.isnan(f):
        return 'NAN'
    r = repr(f)
    if 'e' in r:
        m, e = r.split('e')
        if '.' not in m:
            m += '.0'
        r = m + 'e' + e
    return r


def esc(s):
    out = []
    for ch in s:
        if ch == '\\': out.append('\\\\')
        elif ch == '"': out.append('\\"')
        elif ch == '\n': out.append('\\n')
        elif ch == '\t': out.append('\\t')
        elif ch == '\r': out.append('\\r')
        elif ord(ch) < 32: out.append('\\u%04x' % ord(ch))
        else: out.append(ch)
    return '"' + ''.join(out) + '"'


def dvariant(b, o):
    h = u32(b, o)
    t = h & 0xFF
    f64 = h & (1 << 16)
    p = o + 4
    if t == 0:
        return 'null', 4
    if t == 1:
        return ('true' if u32(b, p) else 'false'), 8
    if t == 2:
        if f64:
            return str(struct.unpack_from('<q', b, p)[0]), 12
        return str(struct.unpack_from('<i', b, p)[0]), 8
    if t == 3:
        if f64:
            return fmt_float(struct.unpack_from('<d', b, p)[0]), 12
        return fmt_float(struct.unpack_from('<f', b, p)[0]), 8
    if t == 4:
        s, n = dstr(b, p)
        return esc(s), 4 + n
    if t == 21:  # STRING_NAME
        s, n = dstr(b, p)
        return '&' + esc(s), 4 + n
    if t == 22:  # NODE_PATH
        nc = u32(b, p) & 0x7FFFFFFF
        sc = u32(b, p + 4)
        fl = u32(b, p + 8)
        if fl & 2:
            sc += 1
        q = p + 12
        names, subs = [], []
        for i in range(nc + sc):
            s, n = dstr(b, q)
            q += n
            (names if i < nc else subs).append(s)
        path = ('/' if fl & 1 else '') + '/'.join(names)
        if subs:
            path += ':' + ':'.join(subs)
        return '^' + esc(path), q - o
    raise ValueError('unsupported variant type %d' % t)


def decompile(data):
    assert data[:4] == b'GDSC', 'bad magic'
    ver = u32(data, 4)
    dsize = u32(data, 8)
    if dsize:
        buf = subprocess.run(['zstd', '-d', '-c'], input=data[12:], capture_output=True, check=True).stdout
        assert len(buf) == dsize
    else:
        buf = data[12:]
    idc, cc, lc, tc = u32(buf, 0), u32(buf, 4), u32(buf, 8), u32(buf, 16)
    o = 20
    idents = []
    for _ in range(idc):
        n = u32(buf, o); o += 4
        chars = []
        for j in range(n):
            chars.append(chr(u32(bytes(x ^ 0xb6 for x in buf[o + j * 4:o + j * 4 + 4]), 0)))
        o += n * 4
        idents.append(''.join(chars))
    consts = []
    for _ in range(cc):
        s, n = dvariant(buf, o)
        consts.append(s); o += n
    lines, cols = {}, {}
    for _ in range(lc):
        lines[u32(buf, o)] = u32(buf, o + 4); o += 8
    for _ in range(lc):
        cols[u32(buf, o)] = u32(buf, o + 4); o += 8
    toks = []
    for _ in range(tc):
        tt = u32(buf, o) if buf[o] & 0x80 else buf[o]
        if buf[o] & 0x80:
            o += 4
        else:
            o += 1
        line = u32(buf, o); o += 4
        typ = TYPES[tt & 0x7F]
        val = tt >> 8
        if typ in ('IDENTIFIER',):
            text = idents[val]
        elif typ == 'ANNOTATION':
            text = idents[val]
        elif typ in ('LITERAL', 'ERROR'):
            text = consts[val]
        else:
            text = TEXT.get(typ, '<%s>' % typ)
        toks.append((typ, text, line))
    assert o == len(buf), (o, len(buf))
    return ver, render(toks, lines, cols)


NO_SPACE_BEFORE = {')', ']', '}', ',', ':', '.', ';'}
NO_SPACE_AFTER = {'(', '[', '{', '.', '$', '@', '!', '~', '&', '^'}
BINOPS = {'<', '<=', '>', '>=', '==', '!=', '&&', '||', '&', '|', '^', '<<', '>>', '+', '-', '*', '**', '/', '%',
          '=', '+=', '-=', '*=', '**=', '/=', '%=', '<<=', '>>=', '&=', '|=', '^=', '->', 'and', 'or', 'in', 'is',
          'as', 'not'}
VALUE_END = {'IDENTIFIER', 'LITERAL', 'PARENTHESIS_CLOSE', 'BRACKET_CLOSE', 'BRACE_CLOSE', 'CONST_PI', 'CONST_TAU',
             'CONST_INF', 'CONST_NAN', 'SELF', 'UNDERSCORE'}


def render(toks, lines, cols):
    out_lines = {}
    cur_line = None
    cur = []
    prev = None
    first_line = toks[0][2] if toks else 1

    def flush():
        if cur_line is not None:
            out_lines.setdefault(cur_line, []).append(''.join(cur))

    for i, (typ, text, line) in enumerate(toks):
        if i == 0 or i in lines:
            flush()
            cur_line = lines.get(i, first_line)
            col = cols.get(i, 1)
            cur = ['\t' * ((col - 1) // 4)]
            prev = None
        piece = text
        if typ == 'ANNOTATION':
            piece = text  # identifier already includes '@'
        if prev is not None:
            ptyp, ptext = prev
            space = True
            if text in NO_SPACE_BEFORE and typ not in ('LITERAL', 'IDENTIFIER'):
                space = False
            if ptext in NO_SPACE_AFTER and ptyp not in ('LITERAL', 'IDENTIFIER'):
                space = False
            if ptyp == 'ANNOTATION' and text == '(':
                space = False
            if typ in ('PARENTHESIS_OPEN', 'BRACKET_OPEN') and (ptyp in VALUE_END or ptyp in ('SUPER', 'PRELOAD', 'FUNC') or ptyp == 'ANNOTATION'):
                space = False
            if ptyp == 'FUNC' and typ == 'PARENTHESIS_OPEN':
                space = False
            # unary minus/plus: previous token is not a value
            if ptyp in ('MINUS', 'PLUS') and prev_prev_is_operator:
                space = False
            if text == ':' and typ == 'COLON':
                space = False
            if ptyp == 'COLON' and typ == 'EQUAL':
                space = False
            if ptyp == 'IDENTIFIER' and ptext.startswith('@') is False and False:
                pass
            if space:
                cur.append(' ')
        # track unary operator context
        if typ in ('MINUS', 'PLUS'):
            prev_prev_is_operator = prev is None or prev[0] not in VALUE_END
        else:
            prev_prev_is_operator = False
        cur.append(piece)
        prev = (typ, text)
    flush()
    if not out_lines:
        return ''
    maxl = max(out_lines)
    res = []
    for ln in range(1, maxl + 1):
        if ln in out_lines:
            res.append(' '.join(s if k == 0 else s.lstrip('\t') for k, s in enumerate(out_lines[ln])))
        else:
            res.append('')
    return '\n'.join(res) + '\n'


prev_prev_is_operator = False

if __name__ == '__main__':
    for path in sys.argv[1:]:
        data = open(path, 'rb').read()
        ver, src = decompile(data)
        dst = path[:-4] + '.gd'
        open(dst, 'w').write(src)
        print(path, 'v%d' % ver, '->', dst, len(src.splitlines()), 'lines')
