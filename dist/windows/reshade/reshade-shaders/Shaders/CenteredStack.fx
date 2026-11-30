#include "ReShade.fxh"
#include "LargePanel.fxh"
#include "LargeTouchShadow.fxh"
texture OriginalStack { Width=BUFFER_WIDTH; Height=BUFFER_HEIGHT; Format=RGBA8; };
sampler StackSource { Texture=OriginalStack; };
float4 SaveStack(float4 pos:SV_Position,float2 uv:TEXCOORD):SV_Target {
    return tex2D(ReShade::BackBuffer,uv);
}
technique StackInput { pass { VertexShader=PostProcessVS; PixelShader=SaveStack; RenderTarget=OriginalStack; } }

texture StackBody < source="CenteredBlack2DS.png"; > { Width=1600; Height=1600; Format=RGBA8; };
sampler Body { Texture=StackBody; };
texture StackDesk < source="CitraLacquerDesk.png"; > { Width=380; Height=174; Format=RGBA8; };
sampler Desk { Texture=StackDesk; };
texture StackBrand < source="StackBrandMaterial.png"; > { Width=594; Height=118; Format=RGBA8; };
sampler Brand { Texture=StackBrand; };
texture StackShadow < source="StackDeskShadow.png"; > { Width=800; Height=800; Format=RGBA8; };
sampler ShadowMap { Texture=StackShadow; };
float silhouette(float2 p) {
    if(any(p<float2(62,146)) || any(p>float2(1540,1445))) return 0;
    // Only the outline sees the studio backdrop. All controls are opaque.
    if(all(p>float2(104,382)) && all(p<float2(1500,1360))) return 1;
    if(all(p>float2(320,165)) && all(p<float2(1280,1430))) return 1;
    float3 sampleColor=tex2Dlod(Body,float4(p/1600.0,0,0)).rgb;
    return 1-smoothstep(0.43,0.69,max(sampleColor.r,max(sampleColor.g,sampleColor.b)));
}
// Round half pixels upward, matching the native framebuffer rectangle.
int2 panelEdge(int2 offset) {
    int2 size=int2(BUFFER_WIDTH,BUFFER_HEIGHT);
    bool widthLimited=size.x*1160<size.y*1760;
    int numerator=widthLimited?size.x:size.y;
    int denominator=widthLimited?1760:1160;
    return (size*denominator+2*offset*numerator+denominator)/(2*denominator);
}
float4 RenderStack(float4 pos:SV_Position,float2 uv:TEXCOORD):SV_Target {
    float2 size=float2(BUFFER_WIDTH,BUFFER_HEIGHT);
    float k=min(size.x/1760.0,size.y/1160.0);
    float2 center=size*0.5;
    float2 p=(pos.xy-center)/k+float2(800,749);
    float3 photo=tex2D(Body,saturate(p/1600.0)).rgb;
    // The supplied photograph has a light studio backdrop. Keep the dark body
    // silhouette, including the rounded shoulders, and light it against the desk.
    float opacity=silhouette(p);
    float3 shadow=tex2D(ShadowMap,saturate(p/1600.0)).rgb;
    float2 tile=1.0-abs(frac(pos.xy/float2(752,224))*2.0-1.0);
    float3 desk=tex2D(Desk,(float2(2,44)+tile*float2(376,112))/float2(380,174)).rgb;
    float2 light=(uv-float2(0.25,0.15))*float2(1.1,1.0);
    float satin=0.91+0.20*exp(-2.8*dot(light,light));
    float bodyLight=smoothstep(-0.3,1.2,dot((p-float2(60,146))/float2(1480,1300),float2(0.55,0.45)));
    photo*=lerp(0.94,1.0,bodyLight);
    float3 result=lerp(desk*0.66*(satin+0.09*smoothstep(0.0,1.0,uv.y))*(1-0.35*shadow.r)*(1-0.52*shadow.g)*(1-0.46*shadow.b),photo,opacity);
    float markRight=min(1668.0,800.0+(center.x-8.0)/k);
    float2 mark=float2((p.y-626.0)/682.0,(markRight-p.x)/(682.0*70.0/546.0));
    float2 markUV=(mark*float2(546,70)+24)/float2(594,118);
    if(all(markUV>=0)&&all(markUV<=1)){
        float3 material=tex2D(Brand,markUV).rgb;
        float silver=material.g/max(material.r,0.001);
        float shade=saturate(0.68*mark.x+0.32*(1-mark.y));
        float3 ink=lerp(result*0.14,0.68+0.20*shade+0.15*desk,silver);
        result=lerp(result+0.095*material.b,ink,material.r);
    }
    bool upper=p.y<800;
    float2 extent=float2(upper?400:320,240);
    float2 lo=float2(panelEdge(int2(upper?-400:-320,upper?-456:72)));
    float2 hi=float2(panelEdge(int2(upper?400:320,upper?24:552)));
    float2 inner=clamp(pos.xy,lo+0.5,hi-0.5);
    float2 outside=abs(pos.xy-inner);
    float gap=max(outside.x,outside.y);
    float3 color=upper?LargePanel((inner-lo)/(hi-lo)):tex2D(StackSource,inner/size).rgb;
    if(all(pos.xy>=lo)&&all(pos.xy<hi)){
        result=upper?color:ShadeTouch(color,(pos.xy-lo)/(hi-lo));
    } else if(upper){
        // Trace the photographed glass edge in body-texture coordinates.
        // The top rail rises toward the right and the sides flare near the bottom.
        float v=saturate((p.y-264.0)/532.0);
        float h=saturate((p.x-377.0)/850.0);
        float2 glassLo=float2(lerp(378.0,375.0,v),lerp(265.5,261.5,h));
        float2 glassHi=float2(lerp(1225.0,1229.0,v),796.5);
        float radius=19.0;
        float2 q=abs(p-(glassLo+glassHi)*0.5)-(glassHi-glassLo)*0.5+radius;
        float d=length(max(q,0.0))+min(max(q.x,q.y),0.0)-radius;
        float coverage=saturate(0.5-d*k);
        if(coverage>0.0){
            float2 uvEdge=(inner-lo)/(hi-lo);
            float2 delta=(pos.xy-inner)/k;
            float2 rim=clamp(delta/float2(23,delta.y<0?28:21),-1.0,1.0);
            float2 atlas=(lerp(float2(62,192),float2(1950,1309),uvEdge)
                          +rim*float2(rim.x<0?61:62,rim.y<0?55:56))/float2(2560,1440);
            float3 reflected=tex2D(ReShade::BackBuffer,atlas).rgb;
            result+=reflected*(0.86*coverage)*(1-result);
        }
    }
    return float4(result,1);
}
technique CenteredStack { pass { VertexShader=PostProcessVS; PixelShader=RenderStack; } }
