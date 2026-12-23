# tiny edit helper: Ed(path) keeps the file's line endings; rep(a, b) must match exactly n times
class Ed:
    def __init__(self, p):
        self.p = p
        raw = open(p, encoding='utf-8', newline='').read()
        self.crlf = '\r\n' in raw
        self.s = raw.replace('\r\n', '\n')
    def rep(self, a, b, n=1):
        c = self.s.count(a)
        assert c == n, (a[:90], c)
        self.s = self.s.replace(a, b)
    def save(self):
        out = self.s.replace('\n', '\r\n') if self.crlf else self.s
        open(self.p, 'w', encoding='utf-8', newline='').write(out)
L = 'Contents/mods/HumanNature/common/media/lua/shared/HumanNature/'
C = 'Contents/mods/HumanNature/common/media/lua/client/HumanNature/'
