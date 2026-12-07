Elisabeth is rendered straight from her FBX (skeleton, skin weights, face shapes, toon textures) by a small software renderer:
  render.c   toon rasteriser (gcc -O3 -shared -fPIC -o librender.so render.c -lm)
  fbxparse.py, rig.py   FBX reader, skeleton, skinning, face shapes, arm IK
  hands.py   finger presets    anim.py   curves, idle layer, spring physics for hair and skirt
  clips.py, clipdefs.py   the actions and the talking clips (wave, cheer, shy, think, surprised, happy, wink, peace, annoyed, sleepy, petted)
  r3d.py, frame.py, driver.py, render_all.py   rendering (python3 render_all.py idle_a idle_b wave ...)
Paths inside point at the folder with the unpacked FBX (mesh.fbx and the textures); edit FB in r3d.py.
The mouth is removed by painting the lips' triangles in plain skin colour (r3d.py, Scene.__init__).
crop30.py trims every clip's pictures to the part of the frame the clip uses (crops30.json) and saves the single 30 fps set.
make_bubbles.py draws the speech card pictures (bubble_card.png and one bubble_text_<clip>.png per phrase).
