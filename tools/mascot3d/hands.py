import numpy as np
FING=['Index','Middle','Ring','Pinky']
def curl_delta(side,curls,thumb=None,spread=0.0):
    """curls: dict finger -> (c1,c2,c3) degrees of curl (positive curls toward the palm). Returns bone deltas (world-axis deltas of the bind pose)."""
    sgn=-1.0 if side=='Left' else 1.0          # curl axis is -Z for the left hand, +Z for the right (mirror)
    d={}
    for f,(a,b,c) in curls.items():
        for k,v in enumerate((a,b,c)): d[f'{side}Hand{f}{k+1}']=(0,0,sgn*v)
    if thumb is not None:
        for k,(rx,ry,rz) in enumerate(thumb): d[f'{side}HandThumb{k+1}']=(rx,ry,rz)
    return d
HANDS={
 'relaxed':{'Index':(12,18,12),'Middle':(16,22,16),'Ring':(20,26,18),'Pinky':(24,30,20)},
 'open':{'Index':(2,4,2),'Middle':(2,4,2),'Ring':(2,4,2),'Pinky':(4,6,3)},
 'fist':{'Index':(75,85,60),'Middle':(80,90,65),'Ring':(82,92,65),'Pinky':(82,92,65)},
 'peace':{'Index':(2,2,2),'Middle':(2,2,2),'Ring':(80,90,65),'Pinky':(82,92,65)},
 'point':{'Index':(2,2,2),'Middle':(80,90,65),'Ring':(82,92,65),'Pinky':(82,92,65)},
 'soft':{'Index':(25,35,25),'Middle':(30,40,28),'Ring':(34,44,30),'Pinky':(38,48,32)},
}
