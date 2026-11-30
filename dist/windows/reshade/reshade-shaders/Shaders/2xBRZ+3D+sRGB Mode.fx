/*
   Hyllian's 2xBR v3.5abcd + DDT Shader - ported to GLSL by 2015 guest(r)

   Copyright (C) 2011 Hyllian/Jararaca - sergiogdb@gmail.com

   Hyllian's Data Dependent Triangulation Shader



Copyright (C) 2011-2012 Hyllian/Jararaca - sergiogdb@gmail.com

   This program is free software; you can redistribute it and/or
   modify it under the terms of the GNU General Public License
   as published by the Free Software Foundation; either version 2
   of the License, or (at your option) any later version.

   This program is distributed in the hope that it will be useful,
   but WITHOUT ANY WARRANTY; without even the implied warranty of
   MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
   GNU General Public License for more details.

   You should have received a copy of the GNU General Public License
   along with this program; if not, write to the Free Software
   Foundation, Inc., 59 Temple Place - Suite 330, Boston, MA  02111-1307, USA.

Shader notes:

	Shader level 1: a cornering

	Shader level 2: b cornering

	Shader level 3: c cornering

	Shader level 4: d cornering

*/


/*
   2017.11.20, by teamwei

   首先感谢代码的原作者！
   本人在源代码的基础上强化3D效果，新增CRT电视效果、sRGB效果
   加强对2D和3D画面的优化，尽可能做到2D+3D完美结合的画面
   如果对画面不满意，可自行修改代码（部分中文注释）

*/

// teamwei-2xBRZ 3D sRGB CRT v2 shader.
// transplant By Xue.

uniform bool Enhance3DModel <
	ui_type = "drag";
	ui_label = "不过滤3D物体";
	ui_tooltip = "对识别的3D物体不进行柔化过滤";
	> = true;
uniform float NTSC <
	ui_type = "drag";
	ui_min = 0.0; ui_max = 1.0; ui_step = 0.01;
	ui_label = "NTSC色彩";
	> = 0.0;
uniform float2 SourceResolution <
	ui_type = "drag";
	ui_min = 1.0; ui_max = 10000.0; ui_step = 1.0;
	ui_label = "原生像素分辨率";
	> = float2(320.0, 240.0);
uniform bool Stretching <
	ui_type = "drag";
	ui_label = "是否拉伸画面？";
	> = 0;
uniform float2 ScreenAspectRatio <
	ui_type = "drag";
	ui_min = 0.0; ui_max = 10000.0; ui_step = 0.1;	
	ui_label = "屏幕像素比例";
	> = float2(0.0, 0.0);



#include "Reshade.fxh"

texture   FragmentBuffer1{ Width = BUFFER_WIDTH; Height = BUFFER_HEIGHT; Format = RGBA8; };
sampler2D SamplerFragmentBuffer1{ Texture = FragmentBuffer1; };

static const int Quality = 3;
static const float3 c_ch = float3(1.0, 1.0, 1.0);  //  rgb color channel intensity
static const float3 dtt = float3(65536.0, 255.0, 1.0);


float reduce(float3 color)
{
	return dot(color, dtt);
}

float3 bilinear(float p, float q, float3 A, float3 B, float3 C, float3 D)
{
	return ((1 - p)*(1 - q)*A + p * (1 - q)*B + (1 - p)*q*C + p * q*D);
}

float GET_RESULT(float A, float B, float C, float D)
{
	return (sign(abs(A - C) + abs(A - D)) - sign(abs(B - C) + abs(B - D)));
}


static const float coef = 2.0;
static const float3  rgbw = float3(14.352, 28.176, 5.472);
static const float XBR_EQ_THRESHOLD = 15.0;

bool4 notEqual(float4 A, float4 B)
{
	return bool4(A.x!=B.x,A.y!=B.y,A.z!=B.z,A.w!=B.w);
}

bool4 lessThan(float4 A, float4 B)
{
	return bool4(A.x<B.x,A.y<B.y,A.z<B.z,A.w<B.w);
}

bool4 lessThanEqual(float4 A, float4 B)
{
	return bool4(A.x<=B.x,A.y<=B.y,A.z<=B.z,A.w<=B.w);
}

bool4 greaterThanEqual(float4 A, float4 B)
{
	return bool4(A.x>=B.x,A.y>=B.y,A.z>=B.z,A.w>=B.w);
}

float4 noteq(float4 A, float4 B)
{
	return float4(notEqual(A, B));
}

float4 not(float4 A)
{
	return float4(1.0,1.0,1.0,1.0) - A;
}

float4 df(float4 A, float4 B)
{
	return abs(A - B);
}

float4 eq(float4 A, float4 B)
{
	return float4(lessThan(df(A, B), float4(XBR_EQ_THRESHOLD,XBR_EQ_THRESHOLD,XBR_EQ_THRESHOLD,XBR_EQ_THRESHOLD)));
}


float4 weighted_distance(float4 a, float4 b, float4 c, float4 d, float4 e, float4 f, float4 g, float4 h)
{
	return (df(a, b) + df(a, c) + df(d, e) + df(d, f) + 4.0*df(g, h));
}

float3 texture2d(float2 texcoord,float2 texelDelta) {

	const float2 dx = float2(texelDelta.x, 0.0);
	const float2 dy = float2(0.0,texelDelta.y);
	const float2 x2 = float2(texelDelta.x*2.0, 0.0);
	const float2 y2 = float2(0.0, texelDelta.y*2.0);
	const float4 xy = float4(texelDelta, -texelDelta);
	const float4 zw = float4(texelDelta.x*2.0, texelDelta.y, -texelDelta.x*2.0, -texelDelta.y*2.0);
	const float4 wz = float4(texelDelta.x, texelDelta.y*2.0, -texelDelta.x, -texelDelta.y*2.0);

	float4  edr, edr_left, edr_up; bool4 px; // px = pixel, edr = edge detection rule
	float4  interp_restriction_lv1, interp_restriction_lv2_left, interp_restriction_lv2_up;
	bool4 nc; // new_color
	float4  fx, fx_left, fx_up; // inequations of straight lines.


	float2 fp = frac(texcoord / texelDelta);
	float2 TexCoord_0 = texcoord - fp * texelDelta + 0.5*texelDelta;

	float3 A = tex2D(ReShade::BackBuffer, TexCoord_0 + xy.zw).xyz;
	float3 B = tex2D(ReShade::BackBuffer, TexCoord_0 - dy).xyz;
	float3 C = tex2D(ReShade::BackBuffer, TexCoord_0 + xy.xw).xyz;
	float3 D = tex2D(ReShade::BackBuffer, TexCoord_0 - dx).xyz;
	float3 E = tex2D(ReShade::BackBuffer, TexCoord_0).xyz;
	float3 F = tex2D(ReShade::BackBuffer, TexCoord_0 + dx).xyz;
	float3 G = tex2D(ReShade::BackBuffer, TexCoord_0 + xy.zy).xyz;
	float3 H = tex2D(ReShade::BackBuffer, TexCoord_0 + dy).xyz;
	float3 I = tex2D(ReShade::BackBuffer, TexCoord_0 + xy.xy).xyz;
	float3 A1 = tex2D(ReShade::BackBuffer, TexCoord_0 + wz.zw).xyz;
	float3 C1 = tex2D(ReShade::BackBuffer, TexCoord_0 + wz.xw).xyz;
	float3 A0 = tex2D(ReShade::BackBuffer, TexCoord_0 + zw.zw).xyz;
	float3 G0 = tex2D(ReShade::BackBuffer, TexCoord_0 + zw.zy).xyz;
	float3 C4 = tex2D(ReShade::BackBuffer, TexCoord_0 + zw.xw).xyz;
	float3 I4 = tex2D(ReShade::BackBuffer, TexCoord_0 + zw.xy).xyz;
	float3 G5 = tex2D(ReShade::BackBuffer, TexCoord_0 + wz.zy).xyz;
	float3 I5 = tex2D(ReShade::BackBuffer, TexCoord_0 + wz.xy).xyz;
	float3 B1 = tex2D(ReShade::BackBuffer, TexCoord_0 - y2).xyz;
	float3 D0 = tex2D(ReShade::BackBuffer, TexCoord_0 - x2).xyz;
	float3 H5 = tex2D(ReShade::BackBuffer, TexCoord_0 + y2).xyz;
	float3 F4 = tex2D(ReShade::BackBuffer, TexCoord_0 + x2).xyz;

	float4 b = float4(dot(B, rgbw), dot(D, rgbw), dot(H, rgbw), dot(F, rgbw));
	float4 c = float4(dot(C, rgbw), dot(A, rgbw), dot(G, rgbw), dot(I, rgbw));
	float4 d = b.yzwx;
	float temE = dot(E, rgbw);
	float4 e = float4(temE,temE,temE,temE);
	float4 f = b.wxyz;
	float4 g = c.zwxy;
	float4 h = b.zwxy;
	float4 i = c.wxyz;
	float4 i4 = float4(dot(I4, rgbw), dot(C1, rgbw), dot(A0, rgbw), dot(G5, rgbw));
	float4 i5 = float4(dot(I5, rgbw), dot(C4, rgbw), dot(A1, rgbw), dot(G0, rgbw));
	float4 h5 = float4(dot(H5, rgbw), dot(F4, rgbw), dot(B1, rgbw), dot(D0, rgbw));
	float4 f4 = h5.yzwx;
	float4 c1 = i4.yzwx;
	float4 g0 = i5.wxyz;

	if (Quality == 0)
	{
		interp_restriction_lv1 = sign(noteq(e, f) * noteq(e, h));
	}
	else if (Quality == 1)
	{
		interp_restriction_lv1 = sign(noteq(e, f) * noteq(e, h) * (not(eq(f, b)) * not(eq(h, d)) + eq(e, i) * not(eq(f, i4)) * not(eq(h, i5)) + eq(e, g) + eq(e, c)));
	}
	else if (Quality == 2)
	{
		interp_restriction_lv1 = sign(noteq(e, f)*noteq(e, h)*(not(eq(f, b))* not(eq(h, d)) + eq(e, i) * not(eq(f, i4)) * not(eq(h, i5)) + eq(e, g) + eq(e, c))  * (noteq(f, f4)* noteq(f, i) + noteq(h, h5) * noteq(h, i) + noteq(h, g) + noteq(f, c) + eq(b, c1) * eq(d, g0)));
	}
	else if(Quality == 3)
	{
		interp_restriction_lv1 = sign(noteq(e, f) * noteq(e, h) * (not(eq(f, b)) * not(eq(f, c)) + not(eq(h, d)) * not(eq(h, g)) + eq(e, i) * (not(eq(f, f4)) * not(eq(f, i4)) + not(eq(h, h5)) * not(eq(h, i5))) + eq(e, g) + eq(e, c)));
	}

	interp_restriction_lv2_left = float4(notEqual(e, g))*float4(notEqual(d, g));
	interp_restriction_lv2_up = float4(notEqual(e, c))*float4(notEqual(b, c));

	edr = float4(lessThan(weighted_distance(e, c, g, i, h5, f4, h, f), weighted_distance(h, d, i5, f, i4, b, e, i)))*interp_restriction_lv1;
	edr_left = float4(lessThanEqual(coef*df(f, g), df(h, c)))*interp_restriction_lv2_left;
	edr_up = float4(greaterThanEqual(df(f, g), coef*df(h, c)))*interp_restriction_lv2_up;

	float3 E0 = E;
	float3 E1 = E;
	float3 E2 = E;
	float3 E3 = E;

	px = lessThanEqual(df(e, f), df(e, h));

	float3 P[4];
	P[0] = px.x ? F : H;
	P[1] = px.y ? B : F;
	P[2] = px.z ? D : B;
	P[3] = px.w ? H : D;
	if (edr.x)
	{
		if (bool(float(edr_left.x) * float(edr_up.x)))
		{
			E3 = lerp(E3, P[0], 0.833333);
			E2 = lerp(E2, P[0], 0.25);
			E1 = lerp(E1, P[0], 0.25);
		}
		else if (edr_left.x)
		{
			E3 = lerp(E3, P[0], 0.75);
			E2 = lerp(E2, P[0], 0.25);
		}
		else if (edr_up.x)
		{
			E3 = lerp(E3, P[0], 0.75);
			E1 = lerp(E1, P[0], 0.25);
		}
		else
		{
			E3 = lerp(E3, P[0], 0.5);
		}
	}
	if (edr.y)
	{
		if (bool(float(edr_left.y) * float(edr_up.y)))
		{
			E1 = lerp(E1, P[1], 0.833333);
			E3 = lerp(E3, P[1], 0.25);
			E0 = lerp(E0, P[1], 0.25);
		}
		else if (edr_left.y)
		{
			E1 = lerp(E1, P[1], 0.75);
			E3 = lerp(E3, P[1], 0.25);
		}
		else if (edr_up.y)
		{
			E1 = lerp(E1, P[1], 0.75);
			E0 = lerp(E0, P[1], 0.25);
		}
		else
		{
			E1 = lerp(E1, P[1], 0.5);
		}
	}
	if (edr.z)
	{
		if (bool(float(edr_left.z) * float(edr_up.z)))
		{
			E0 = lerp(E0, P[2], 0.833333);
			E1 = lerp(E1, P[2], 0.25);
			E2 = lerp(E2, P[2], 0.25);
		}
		else if (edr_left.z)
		{
			E0 = lerp(E0, P[2], 0.75);
			E1 = lerp(E1, P[2], 0.25);
		}
		else if (edr_up.z)
		{
			E0 = lerp(E0, P[2], 0.75);
			E2 = lerp(E2, P[2], 0.25);
		}
		else
		{
			E0 = lerp(E0, P[2], 0.5);
		}
	}
	if (edr.w)
	{
		if (bool(float(edr_left.w) * float(edr_up.w)))
		{
			E2 = lerp(E2, P[3], 0.833333);
			E0 = lerp(E0, P[3], 0.25);
			E3 = lerp(E3, P[3], 0.25);
		}
		else if (edr_left.w)
		{
			E2 = lerp(E2, P[3], 0.75);
			E0 = lerp(E0, P[3], 0.25);
		}
		else if (edr_up.w)
		{
			E2 = lerp(E2, P[3], 0.75);
			E3 = lerp(E3, P[3], 0.25);
		}
		else
		{
			E2 = lerp(E2, P[3], 0.5);
		}
	}
	float3 res = (fp.x < 0.50) ? (fp.y < 0.50 ? E0 : E2) : (fp.y < 0.50 ? E1 : E3);
	return res;
}

//---------------3D画面滤镜效果---------------

float3 SoftAA(float2 texcoord, float2 texelDelta) {

	float2 texelDelta2X;
	float2 texelDelta4X;

	if(Enhance3DModel)
	{
		texelDelta2X = texelDelta * 0.25;
		texelDelta4X = texelDelta * 0.125;
	}
	else
	{
		texelDelta2X = texelDelta * 0.5;
		texelDelta4X = texelDelta * 0.25;
	}
	float2 ratio = texelDelta/ReShade::PixelSize;

	float offset = 1.0;
	if (ratio.x > 4.0) offset = 0.30;

	float x = offset * texelDelta2X.x;
	float y = offset * texelDelta2X.y;

	float4 yx3 = float4(texelDelta4X, -texelDelta4X)*0.8;

	float3 c11 = tex2D(ReShade::BackBuffer, texcoord).xyz;
	float3 s00 = tex2D(ReShade::BackBuffer, texcoord + yx3.zw).xyz;
	float3 s20 = tex2D(ReShade::BackBuffer, texcoord + yx3.xw).xyz;
	float3 s22 = tex2D(ReShade::BackBuffer, texcoord + yx3.xy).xyz;
	float3 s02 = tex2D(ReShade::BackBuffer, texcoord + yx3.zy).xyz;
	float3 c00 = tex2D(ReShade::BackBuffer, texcoord + float2(-x, -y)).xyz;
	float3 c22 = tex2D(ReShade::BackBuffer, texcoord + float2(x, y)).xyz;
	float3 c20 = tex2D(ReShade::BackBuffer, texcoord + float2(x, -y)).xyz;
	float3 c02 = tex2D(ReShade::BackBuffer, texcoord + float2(-x, y)).xyz;
	float3 c10 = tex2D(ReShade::BackBuffer, texcoord + float2(0.0, -y)).xyz;
	float3 c21 = tex2D(ReShade::BackBuffer, texcoord + float2(x, 0.0)).xyz;
	float3 c12 = tex2D(ReShade::BackBuffer, texcoord + float2(0.0, y)).xyz;
	float3 c01 = tex2D(ReShade::BackBuffer, texcoord + float2(-x, 0.0)).xyz;

	float d1 = dot(abs(c00 - c22), c_ch) + 0.001;
	float d2 = dot(abs(c20 - c02), c_ch) + 0.001;
	float hl = dot(abs(c01 - c21), c_ch) + 0.001;
	float vl = dot(abs(c10 - c12), c_ch) + 0.001;
	float m1 = dot(abs(s00 - s22), c_ch) + 0.001;
	float m2 = dot(abs(s02 - s20), c_ch) + 0.001;

	float3 mn1 = min(min(c00, c01), c02);
	float3 mn2 = min(min(c10, c11), c12);
	float3 mn3 = min(min(c20, c21), c22);
	float3 mx1 = max(max(c00, c01), c02);
	float3 mx2 = max(max(c10, c11), c12);
	float3 mx3 = max(max(c20, c21), c22);

	mn1 = min(min(mn1, mn2), mn3);
	mx1 = max(max(mx1, mx2), mx3);

	float3 t1 = (hl*(c10 + c12) + vl * (c01 + c21) + (hl + vl)*c11) / (3.0*(hl + vl));
	float3 t2 = (d1*(c20 + c02) + d2 * (c00 + c22) + (d1 + d2)*c11) / (3.0*(d1 + d2));

	c11 = .25*(t1 + t2 + (m2*(s00 + s22) + m1 * (s02 + s20)) / (m1 + m2));

	float3 dif1 = abs(c11 - mn1) + 0.001*c_ch;
	float3 dif2 = abs(c11 - mx1) + 0.001*c_ch;

	float filterparam = 3.0;      //3D效果等级

	dif1 = float3(pow(dif1.x, filterparam), pow(dif1.y, filterparam), pow(dif1.z, filterparam));
	dif2 = float3(pow(dif2.x, filterparam), pow(dif2.y, filterparam), pow(dif2.z, filterparam));

	c11.r = (dif1.x*mx1.x + dif2.x*mn1.x) / (dif1.x + dif2.x);
	c11.g = (dif1.y*mx1.y + dif2.y*mn1.y) / (dif1.y + dif2.y);
	c11.b = (dif1.z*mx1.z + dif2.z*mn1.z) / (dif1.z + dif2.z);

	return c11;
}
//---------------END---------------


//---------------sRGB画面效果---------------
float3 ntscrgb_2_xyz(float3 c) {

	//Inverse Companding
	float3 v = float3(pow(c.r, 2), pow(c.g, 2), pow(c.b, 2));
	return mul(
		float3x3(0.6068909, 0.1735011, 0.2003480,
			0.2989164, 0.5865990, 0.1144845,
			0.0000000, 0.0660957, 1.1162243),v);
}

// conversion from XYZ to sRGB Reference White D65 ( color space used by windows ) 

float3 xyz_2_srgb(float3 c) {

	float3 v = mul(
		float3x3(3.2404542, -1.5371385, -0.4985314,
			-0.9692660, 1.8760108, 0.0415560,
			0.0556434, -0.2040259, 1.0572252),c);

	//Companding
	v.r = (v.r > 0.0031308) ? ((1.055 * pow(v.r, (1.0 / 2.4))) - 0.055) : 12.92 * v.r;
	v.g = (v.g > 0.0031308) ? ((1.055 * pow(v.g, (1.0 / 2.4))) - 0.055) : 12.92 * v.g;
	v.b = (v.b > 0.0031308) ? ((1.055 * pow(v.b, (1.0 / 2.4))) - 0.055) : 12.92 * v.b;
	return v;
}

float3 ntscrgb_2_srgb(float3 c) {
	return xyz_2_srgb(ntscrgb_2_xyz(c));
}
//---------------END---------------


//---------------判断2D还是3D画面---------------

float diff2D(float2 coord,float2 dx,float2 dy)
{
	float3 c00 = tex2D(ReShade::BackBuffer, coord + 0.25*(-dx - dy)).xyz;
	float3 c20 = tex2D(ReShade::BackBuffer, coord + 0.25*(dx - dy)).xyz;
	float3 c02 = tex2D(ReShade::BackBuffer, coord + 0.25*(-dx + dy)).xyz;
	float3 c22 = tex2D(ReShade::BackBuffer, coord + 0.25*(dx + dy)).xyz;

	float3 mn = min(min(c00, c20), min(c02, c22));
	float3 mx = max(max(c00, c20), max(c02, c22));

	return dot(mx - mn, c_ch);
}
//---------------END---------------

void PS_teamwei_2xBRZ_3D(in float4 posSV : SV_Position, in float2 texCoord : TEXCOORD, out float4 outFragment : SV_Target0)
{
	//	计算放大倍数
	float2 ratio;
	float2 screenSize = ReShade::ScreenSize;
	if (Stretching)
	{
		if (ScreenAspectRatio.x != 0.0 && ScreenAspectRatio.y != 0.0)
		{
			screenSize.x = min(screenSize.x, screenSize.y*ScreenAspectRatio.x / ScreenAspectRatio.y);
			screenSize.y = min(screenSize.y, screenSize.x*ScreenAspectRatio.y / ScreenAspectRatio.x);
		}
		ratio = screenSize / (SourceResolution);
	}
	else
	{
		ratio = screenSize / (SourceResolution);
		ratio.x = min(ratio.x, ratio.y);
		ratio.y = ratio.x;
	}
	float2 texelDelta = ReShade::PixelSize * ratio;
	float2 texelDelta2X = texelDelta * 0.5;

	float2 pos = frac(texCoord / texelDelta2X) - float2(0.5, 0.5); // pos = pixel position
	float2 dir = sign(pos); // dir = pixel direction

	float2 g1 = dir * float2(texelDelta2X.x,0.0);
	float2 g2 = dir * float2(0.0, texelDelta2X.y);

	float3 A = texture2d(texCoord,texelDelta).xyz;
	float3 B = texture2d(texCoord + g1,texelDelta).xyz;
	float3 C = texture2d(texCoord + g2,texelDelta).xyz;
	float3 D = texture2d(texCoord + g1 + g2,texelDelta).xyz;

	float a = reduce(A);
	float b = reduce(B);
	float c = reduce(C);
	float d = reduce(D);
	float p = abs(pos.x);
	float q = abs(pos.y);

	float k = distance(pos, g1);
	float l = distance(pos, g2);

	if (abs(a - d) < abs(b - c))
	{
		if (k < l)
		{
			C = A + D - B;
		}
		else if (k >= l)
		{
			B = A + D - C;
		}
	}
	else if (abs(a - d) > abs(b - c))
	{
		D = B + C - A;
	}

	float3 color = bilinear(p, q, A, B, C, D);

	const float threshold = 0.05;        // xBR algorithm threshold (3D -> 0.0....0.05 -> 2D)'

	float2 fp = frac(texCoord / texelDelta);
	float2 texcoord = texCoord - fp * texelDelta + 0.5*texelDelta;
	float2 locator = sign(fp - float2(0.5000000001, 0.5000000001));
	const float2 dx = float2(texelDelta.x, 0.0);
	const float2 dy = float2(0.0,texelDelta.y);
	float maxdiff = max(max(diff2D(texcoord + locator * dx,dx,dy), diff2D(texcoord + locator * dy,dx,dy)), diff2D(texcoord,dx,dy));

	if (maxdiff >= threshold) { color = SoftAA(texCoord, texelDelta); }

	outFragment = float4(color, 1.0);
}

void PS_sRGB_CRT(in float4 posSV : SV_Position, in float2 texCoord : TEXCOORD, out float4 outFragment : SV_Target0)
{
	float3 color = tex2D(SamplerFragmentBuffer1, texCoord).xyz;
	color = lerp(color, ntscrgb_2_srgb(color), NTSC);   //启用sRGB效果
	outFragment = float4(color, 1.0);
}

technique teamwei_2xBRZ_3D_sRGB_Mod
<
	ui_label = "2D抗锯齿-2xBRZ+3D简化版";
	ui_tooltip = "由雪舞回风移植自teamwei为ePSXe开发的 2xBRZ_3D_sRGB_CRT_v2 滤镜";
>
{
	pass teamwei_2xBRZ_3D_Pass0
	{
		VertexShader = PostProcessVS;
		PixelShader = PS_teamwei_2xBRZ_3D;
		RenderTarget = FragmentBuffer1;
	}
	//因为DX9临时变量不够，只好分成两个Pass
	pass sRGB_CRT_Pass1
	{
		VertexShader = PostProcessVS;
		PixelShader = PS_sRGB_CRT;
	}
}