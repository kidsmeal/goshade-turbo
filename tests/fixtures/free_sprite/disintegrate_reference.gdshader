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
