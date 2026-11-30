texture LCDShadow < source="LargeTouchShadow.png"; > { Width=538; Height=404; Format=RGBA8; };
sampler LCDShadowSampler { Texture=LCDShadow; AddressU=CLAMP; AddressV=CLAMP; };
float3 ShadeTouch(float3 color, float2 local) {
    return color*(1.0-tex2D(LCDShadowSampler,local).r);
}
