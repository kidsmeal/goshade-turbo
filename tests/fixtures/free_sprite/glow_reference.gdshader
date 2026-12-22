shader_type canvas_item;
uniform vec4 glow_color : source_color = vec4(1.,.85,.4,1.);
uniform float radius = 3.;
uniform float intensity = .55;
uniform float rim = .94;
uniform float pulse = 0.;
uniform float pulse_speed = .5;
uniform float frozen_time;
void fragment(){
 vec4 base=texture(TEXTURE,UV);
 vec2 pixel=UV/TEXTURE_PIXEL_SIZE;
 float d=6.;
 float wave=1.-pulse*(.5+.5*cos(frozen_time*6.2831853*pulse_speed));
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
