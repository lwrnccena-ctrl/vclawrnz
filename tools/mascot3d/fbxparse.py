# Minimal binary FBX reader (7.x): returns a tree of (name, props, children)
import struct, zlib
def read_fbx(path):
    d=open(path,'rb').read()
    assert d[:20]==b'Kaydara FBX Binary  ', d[:20]
    ver=struct.unpack_from('<I',d,23)[0]
    big=ver>=7500
    pos=27
    def node(pos):
        if big: end,nprop,plen,nl=struct.unpack_from('<QQQB',d,pos); pos+=25
        else: end,nprop,plen,nl=struct.unpack_from('<IIIB',d,pos); pos+=13
        if end==0: return None,pos
        name=d[pos:pos+nl].decode(); pos+=nl
        props=[]
        for _ in range(nprop):
            t=chr(d[pos]); pos+=1
            if t in 'YCFDIL':
                fmt={'Y':'<h','C':'<?','F':'<f','D':'<d','I':'<i','L':'<q'}[t]; sz=struct.calcsize(fmt)
                props.append(struct.unpack_from(fmt,d,pos)[0]); pos+=sz
            elif t in 'fdilb':
                n,enc,clen=struct.unpack_from('<III',d,pos); pos+=12
                raw=d[pos:pos+clen]; pos+=clen
                if enc==1: raw=zlib.decompress(raw)
                code={'f':'f','d':'d','i':'i','l':'q','b':'?'}[t]
                import array
                props.append(('arr',code,raw))
            elif t in 'SR':
                n=struct.unpack_from('<I',d,pos)[0]; pos+=4
                raw=d[pos:pos+n]; pos+=n
                props.append(raw.decode('utf8','replace') if t=='S' else raw)
        children=[]
        while pos<end:
            c,pos=node(pos)
            if c is None: break
            children.append(c)
        pos=end
        return (name,props,children),pos
    nodes=[]
    while pos<len(d)-200:
        n,pos=node(pos)
        if n is None: break
        nodes.append(n)
    return ver,nodes
def arr(p):
    import numpy as np
    return np.frombuffer(p[2],dtype={'f':'<f4','d':'<f8','i':'<i4','q':'<i8','?':'?'}[p[1]])
