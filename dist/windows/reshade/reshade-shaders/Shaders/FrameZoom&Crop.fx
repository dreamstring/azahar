#include "ReShadeUI.fxh"
#include "ReShade.fxh"

/** Code From CRTGeomMod  */

uniform float2 h_starts <
	ui_type = "drag";
	ui_min = 0.0f;
	ui_max = 100.0f;
	ui_step = 0.05f;
	ui_label = "显示效果水平起始/结束位置(%)";
> = float2(0.0, 100.0);

uniform float2 v_starts <
	ui_type = "drag";
	ui_min = 0.0f;
	ui_max = 100.0f;
	ui_step = 0.05f;
	ui_label = "显示效果垂直起始/结束位置(%)";
> = float2(0.0, 100.0);

uniform float2 overscan <
	ui_type = "slider";
	ui_min = 0.1f;
	ui_max = 200.0f;
	ui_step = 0.1f;
	ui_label = "显示效果缩放 X/Y (%)";
	ui_spacing = 1;
> = float2(100.0, 100.0);

uniform float2 src_offsets <
	ui_type = "drag";
	ui_min = -100.0f;
	ui_max = 100.0f;
	ui_step = 0.05f;
	ui_label = "显示效果方向偏移 X/Y (%)";
> = float2(0.0, 0.0);


#define screen_size float2(ReShade::ScreenSize.x, ReShade::ScreenSize.x * (9.0 / 16.0))
#define inp_video_size int2(0, 0)

static const float arts_ratio = 16.0f / 9.0f;	// 16:9 art files

	  //////////////
	 /// SHADER ///
	//////////////

float StretchRatio()
{
	float stretch_ratio = screen_size.x / screen_size.y;
	return stretch_ratio;
}

float2 VideoSize()
{
	float stretch_ratio = StretchRatio();
	float2 video_size = inp_video_size;
	video_size = float2(screen_size.x, screen_size.x / stretch_ratio);
	return video_size;
}


float ScreenRatio()
{
	return screen_size.x / screen_size.y;
}

float GameRatio()
{
	float2 video_size = VideoSize();
	return video_size.x / video_size.y;
}

float2 F_Ratio()
{
	float game_ratio = GameRatio();
	float screen_ratio = ScreenRatio();
	return float2(1.0, screen_ratio * game_ratio);	// No adjustement over vertical axis 
}

float2 DisplaySize()
{
	float2 ratio = F_Ratio();

	return screen_size / ratio;
}

float2 HStart()
{
	float2 display_size = DisplaySize();

	return float2(h_starts.x * display_size.x / 100.0f, h_starts.y * display_size.x / 100.0f);
}

float2 VStart()
{
	float2 display_size = DisplaySize();

	return float2(v_starts.x * display_size.y / 100.0f, v_starts.y * display_size.y / 100.0f);
}

float2 DimXY(float2 xy)
{
	float2 h_start = HStart();
	float2 v_start = VStart();
	float2 display_size = DisplaySize();

	float2 src_offset = src_offsets * display_size / (100.0f, 100.0f);

	xy = (xy - (0.5f, 0.5f)) / (overscan / (100.0f, 100.0f)) + (0.5f, 0.5f);	// Overscan is useful even without curvature;
	xy.x = (xy.x * (h_start.y - h_start.x) + h_start.x + src_offset.x) / display_size.x;
	xy.y = (xy.y * (v_start.y - v_start.x) + v_start.x + src_offset.y) / display_size.y;
	return xy;
}


float3 AspectRatioPS_Pass2(float4 pos : SV_Position, float2 coord : TEXCOORD) : SV_Target
{
	coord = DimXY(coord);
	return tex2D(ReShade::BackBuffer, coord).rgb;
}

	  ///////////////
	 /// DISPLAY ///
	///////////////

technique AspectRatioPS_Pass2
<
	ui_label = "屏幕位置调整-缩放和裁剪";
	ui_tooltip = "Correct image aspect ratio";
>
{
	pass
	{
		VertexShader = PostProcessVS;
		PixelShader = AspectRatioPS_Pass2;
	}
}
