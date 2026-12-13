from PIL import Image, ImageDraw
import sys
S=8  # 512 -> 4096, then downsample to 1024
img=Image.new('RGB',(512*S,512*S),'#07111e')
d=ImageDraw.Draw(img)
P=lambda pts:[(x*S,y*S) for x,y in pts]
hexa=[(256,80),(409,168),(409,344),(256,432),(103,344),(103,168)]
d.polygon(P(hexa),fill='#112e3b')
d.line(P(hexa+[hexa[0],hexa[1]]),fill='#265565',width=8*S,joint='curve')
d.polygon(P([(256,128),(342,256),(256,384),(170,256)]),fill='#5ce2c7')
d.polygon(P([(256,128),(342,256),(256,232)]),fill='#cbffed')
d.polygon(P([(256,232),(342,256),(256,384)]),fill='#24aa9d')
img.resize((1024,1024),Image.LANCZOS).save(sys.argv[1])
