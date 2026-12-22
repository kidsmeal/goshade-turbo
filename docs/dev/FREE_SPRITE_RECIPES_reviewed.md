# Free sprite recipes
Status: reviewed

## Intent
Let a game drive a sprite breaking into dust in either direction and let an artist add a silhouette glow without recoloring the sprite. The approved studies in SHADER_PARAMETERS.md define the appearance.

## Problem
The old Dissolve does not transport pixels. The old Glow replaces the silhouette with a circle. Preserve both existing stack paths and their behavior for saved projects. Distinguish the new recipes by display name (Disintegrate and Sprite Glow). The picker derives names from recipe file basenames (`gst_main_panel.gd` `_refresh_recipe_buttons`), so the shipped catalog shows Dissolve, Glow, Disintegrate and Sprite Glow with no duplicates, and no `filter/disintegrate` or `filter/sprite_glow` entry exists yet. These are two independent free recipes.

## Design
Use one ordinary color filter per recipe. One filter keeps the controls together and can fetch displaced or neighboring source pixels, which pointwise blends cannot do. Use the reference appendix below as the visual specification. It is study code, not a template to install.

### Disintegrate
Add library/filter/disintegrate.tres (id `filter/disintegrate`, function `disintegrate`, `samples_source = true`, `kind_out = 1`, `taps = 24`, no `GST_TEXEL`) and recipes/disintegrate.tres under addons/goshade_turbo; the basename yields the display name Disintegrate. Set progress 0..1 default 0 with a Manual binding, amount 1, so progress = clamp(0 + input * 1, 0, 1) equals the input. Expose spread 0..2 default 1 and grain 0.5..2 default 1. Document in docs/USAGE.md how gameplay writes `gst_anim_input_l1_progress` (0..1) on the material and how the Manual preview slider scrubs it. Reversing input must reproduce identical pixels. Do not add a clock. Branch before gathering: progress <= 0 outputs GST_SAMPLE(GST_UV) (1 read), progress >= 1 outputs vec4(0.0) (no read). The interior replaces TEXTURE with GST_SAMPLE and UV with GST_UV, has 24 groups and at most 24 reads. Keep the study hash constants, cubic noise, directional offset, group tests and front-to-back coverage. The library hash's different constants redistribute the dust. Keep this math local with bounded loops and scoped variables. Attribute Hash without Sine per the existing library credit: copy `source_code_url` and `source_code_license` (MIT, Copyright (c) 2014 David Hoskins) from library/generative/hash.tres into the manifest, cite it in `source_math`, and list `filter/disintegrate` beside `generative/hash` in the addons/goshade_turbo/README.md credit line. Do not add `generative/hash` to `depends`.

### Sprite Glow
Add library/filter/sprite_glow.tres (id `filter/sprite_glow`, function `sprite_glow`, `samples_source = true`, `kind_out = 1`, `taps = 122`) and recipes/sprite_glow.tres. Params: `glow_color` type `color` default Color(1, 0.85, 0.4, 1); `radius` with texel_min 1, texel_max 5, texel_default 3 source pixels (uv range below); `intensity`, `rim` and `pulse_depth` each 0..1; `pulse_level` 0..1 default 0, labelled as the animated pulse. These are the shared RGBA and the four SHADER_PARAMETERS.md sliders plus the animation target. Ship B (3, .55, .94, 0). Document A (4, .83, 0, 0) and C (5, .88, .52, .68) as settings on that recipe. Bind `pulse_level` to Time, waveform pulse, amount 1, phase 0, speed 0.5, reverse off, base 0 (the GSTAnimation.defaults result). Codegen yields level = 0.5 - 0.5 * cos(TAU * 0.5 * t), so wave = 1 - depth * (1 - level) = 1 - depth * (0.5 + 0.5 * cos(TAU * 0.5 * t)), identical to the study at phase 0. Zero depth stays static. Use Animate for frequency.
New layers start in texel units (`GSTUndo._write_unit_default`). The UI has no unit switch; a `uv` layer arrives only through a loaded stack or header, with values unconverted. The template's only use of radius is `vec2 radius_uv = GST_PARAM(radius) * GST_TEXEL;`. It sets `vec2 cell = GST_TEXEL; if (cell.x >= 1.0 && cell.y >= 1.0) cell = vec2(1.0 / 128.0);`, `float radius_cells = radius_uv.x / cell.x;`, `pixel = GST_UV / cell` and samples at `center * cell`. Texel mode: cell is one source pixel and radius_cells equals radius. UV mode (GST_TEXEL expands to vec2(1.0)): a fixed 128 × 128 normalized grid, radius min 0.0078125, max 0.0390625, default 0.0234375 (1/128..5/128, 3/128), radius_cells 1..5. A texel size of 1 occurs only for a one-pixel-wide input, which cannot hold the required padding. Document in docs/USAGE.md that UV-mode cells are non-square on non-square textures. Update the `gst_layer.gd` unit comment from five to six GST_TEXEL filters.
Declare 122 reads including base. Skip the loop when base alpha >= 1, as the study does. Before sampling, skip a cell whose r2 >= 1 and whose rim distance length(max(abs(center - pixel) - 0.5, vec2(0.0))) >= 0.72; such a cell adds nothing to sum or edge, so output is unchanged. Preserve partial coverage and composite behind the source. Require transparent padding at least the radius on all sides: 5 source pixels covers every texel-mode setting; in UV mode padding must be at least radius_uv of each dimension (up to 5/128). Explain in docs/USAGE.md that glow beyond the texture rect is clipped.

## Contracts touched
Use source/texture as layer 0, identity UV, filter layer 1 with samples_source, color_alpha output and direct source binding. Use existing filter tokens and scoped identifiers. Keep `TAP_PRODUCT_CAP` 16 unchanged. Declare worst-case taps: Disintegrate 24, Sprite Glow 122. Test that rewiring either input onto a generated layer whose tap closure contains any filter is refused with the existing `product_cap` reason (24 or 122 times at least 1 exceeds 16), and that a filter-free generated input stays legal under existing policy. No changes to schema, generator semantics or tap policy. Use current animated stack serialization. Include manifest attribution, reference stacks, roster expectations and goldens. Preserve existing recipe output. Document usage, including the 122-read cost over generated inputs, in docs/USAGE.md and performance results in docs/dev/SHADER_PARAMETERS.md.

## Verification and edge cases
Test each recipe independently through GST. Exercise picker, slider edits, save/reopen, uniform overrides, export and header recovery. Check editor smoke and standalone game material with no helper. Run full headless tests on Godot 4.4, 4.6.2 and 4.7. Exercise Compatibility, Mobile and Forward+ on available hardware and record exact combinations and gaps.
Compare preview and export on the same renderer with the independent approved shader below. Use synthetic transparent padded non-square inputs with dark, bright and fractional-alpha pixels. Use nearest texture filtering, the same color space and white modulate on both paths. Use straight RGBA captures with blending disabled for comparison, tolerance 1/255 per channel. Copy the appendix shaders into tests as reference fixtures. Freeze time by setting `gst_anim_time` on the GST material and replacing TIME with an equal uniform in the Glow fixture. Check Disintegrate over a four second ramp at 24 fps: progress k/96 for k = 0..96, forward and back. Each frame matches the reference within 1/255, and each reverse frame equals the forward frame at the same progress exactly. Verify spread and grain extremes. Check Glow A/B/C including pulse level 0, 0.5 and 1 (frozen t = 0, 0.5 and 1 s), radius extremes, solid interiors, empty sources and clipped edges. Profile optimized Glow against the reference under identical load with warmup, reporting hardware, frame times and sample reductions. Accept only when the GST Glow median frame time over three runs of 600 frames after 120 warmup frames is no higher than the reference's on the same hardware; otherwise investigate before acceptance.

## Out of scope
No new animation sources, automatic padding, atlas handling, Auto Fit, paid recipes or private art.

## Open questions
None.

## Approved reference shaders

### Disintegrate

~~~glsl
shader_type canvas_item;
uniform float progress : hint_range(0.,1.) = 0.;

uniform float spread=1.;
uniform float grain=1.;
float hash(vec2 v){
 vec3 p=fract(v.xyx*vec3(.1031,.1030,.0973));
 p+=dot(p,p.yzx+33.33);
 return fract((p.x+p.y)*p.z);
}
float noise(vec2 p){
 vec2 i=floor(p),f=fract(p);
 f=f*f*(3.-2.*f);
 return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+1.),f.x),f.y);
}
void fragment(){
 vec4 original=texture(TEXTURE,UV);
 float t=progress;
 vec2 p=UV-.5;
 vec4 sum=vec4(0.);
  float cells=48./grain;
  for(int i=0;i<24;i++){
   float n=float(i);
   
   float a=hash(vec2(n,3.))*6.28318;
   float start=.06+.54*(n/24.);
   float u=clamp((t-start)/.39,0.,1.);
   
   vec2 delta=vec2(.34*u*u,.13*sin(a)*u-.12*u*u);
   delta.x+=.022*sin(8.*u+a)*u;
   vec2 q=(p-delta*spread+.5);
   vec2 id=floor(q*cells);
   float r=hash(id);
   
   float group=clamp((.76-(id.x+.5)/cells)*1.55+.23*(r-.5)+.17*(noise(id*.24)-.5),0.,.9999);
   if(int(group*24.)!=i)continue;
   vec4 c=texture(TEXTURE,clamp(q,vec2(.001),vec2(.999)));
   vec2 f=abs(fract(q*cells)-.5);
   float edge=max(f.x,f.y);
   float size=.6-.49*u;
   float alpha=(1.-smoothstep(.43,.5,max(abs(p.x),abs(p.y))))*c.a*(1.-smoothstep(size-.09,size+.01,edge))*(1.-smoothstep(.18,1.,u));
   sum+=vec4(c.rgb*alpha,alpha)*(1.-sum.a);
  }
 COLOR=vec4(sum.rgb/max(sum.a,.0001),sum.a);
 if(t<=0.)COLOR=original;
 if(t>=1.)COLOR=vec4(0.);
}
~~~

### Glow

~~~glsl
shader_type canvas_item;
uniform vec4 glow_color : source_color = vec4(1.,.85,.4,1.);
uniform float radius = 3.;
uniform float intensity = .55;
uniform float rim = .94;
uniform float pulse = 0.;
uniform float pulse_speed = .5;
void fragment(){
 vec4 base=texture(TEXTURE,UV);
 vec2 pixel=UV/TEXTURE_PIXEL_SIZE;
 float d=6.;
 float wave=1.-pulse*(.5+.5*cos(TIME*6.2831853*pulse_speed));
 float width=radius*mix(.72,1.,wave);
 float sum=0.;
 if(base.a<1.){
  for(int y=-5;y<=5;y++){
   for(int x=-5;x<=5;x++){
    vec2 center=floor(pixel)+.5+vec2(float(x),float(y));
    float mask=texture(TEXTURE,center*TEXTURE_PIXEL_SIZE).a;
    vec2 offset=(center-pixel)/width;
    float r2=dot(offset,offset);
    sum+=mask*exp(-4.2*r2)*(1.-smoothstep(.75,1.,r2));
    if(mask>.5)d=min(d,length(max(abs(center-pixel)-.5,vec2(0.))));
   }
  }
 }
 float soft=min(1.,sum*3.4/(width*width));
 float edge=rim*(1.-smoothstep(.05,.72,d));
 vec3 light=mix(glow_color.rgb,vec3(1.),edge*.65);
 float behind=clamp((soft*intensity+edge)*wave,0.,1.)*glow_color.a*(1.-base.a);
 float alpha=base.a+behind;
 COLOR=vec4((base.rgb*base.a+light*behind)/max(alpha,.0001),alpha);
}
~~~

