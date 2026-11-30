// Black large-screen preset, CRT style 2, before letterboxing in Present.
float3 LargePanel(float2 local) {
    float2 size=float2(BUFFER_WIDTH,BUFFER_HEIGHT);
    float2 lo=float2(0.024,0.132), hi=float2(0.764,0.912);
    return tex2D(ReShade::BackBuffer,clamp(lerp(lo,hi,saturate(local)),lo+0.5/size,hi-0.5/size)).rgb;
}

// Read the large preset's mirror pass before Present, with its original bezel opacity.
texture MainBezel < source="bezel_black3_rf.png"; > { Width=2560; Height=1440; Format=RGBA8; };
sampler MainBezelSampler { Texture=MainBezel; };
float3 LargeGlass(float2 local,float2 margins,float bottomMargin,float3 shell) {
    float2 edge=saturate(local);
    float2 delta=local-edge;
    float2 offset=delta/float2(margins.x,delta.y>0?bottomMargin:margins.y);
    float rim=max(abs(offset.x),abs(offset.y));
    if(rim>=1) return shell;
    float2 aperture=lerp(float2(62,192),float2(1950,1309),edge);
    float2 atlas=(aperture+offset*float2(offset.x<0?61:62,offset.y<0?55:56))/float2(2560,1440);
    float3 reflected=tex2D(ReShade::BackBuffer,atlas).rgb;
    // The large layout's inset touchscreen overlaps the lower right rail.
    // Its upper right rail has the matching bevel profile without the inset.
    float2 bezelUV=atlas;
    if(atlas.x>0.76 && atlas.y>0.61)
        bezelUV.y=(192.0+1309.0)/1440.0-atlas.y;
    float4 bezel=tex2D(MainBezelSampler,bezelUV);
    return lerp(lerp(reflected,bezel.rgb,bezel.a),shell,smoothstep(0.94,1.0,rim));
}
