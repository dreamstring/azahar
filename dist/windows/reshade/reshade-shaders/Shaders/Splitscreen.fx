/*------------------.
| :: Description :: |
'-------------------/

	Splitscreen (version 2.0)

	Author: CeeJay.dk
	License: MIT

	About:
	Displays the image before and after it has been modified by effects using a splitscreen
    

	Ideas for future improvement:
    *

	History:
	(*) Feature (+) Improvement (x) Bugfix (-) Information (!) Compatibility
	
	Version 1.0
    * Does a splitscreen before/after view
    
	Version 2.0
    * Ported to Reshade 3.x
    * Added UI settings.
    * Added Diagonal split mode
    - Removed curvy mode. I didn't like how it looked.
    - Threatened other modes to behave or they would be next.
*/

/*------------------.
| :: UI Settings :: |
'------------------*/

#include "ReShadeUI.fxh"

uniform int splitscreen_mode <
    ui_type = "combo";
    ui_label = "Mode";
    ui_tooltip = "Choose a mode";
    //ui_category = "";
    ui_items = 
    "混合 0.69/0.31 split\0"
    "大屏 0.79/0.21 split\0"
    ;
> = 0;

/*---------------.
| :: Includes :: |
'---------------*/

#include "ReShade.fxh"


/*-------------------------.
| :: Texture and sampler:: |
'-------------------------*/

texture Before { Width = BUFFER_WIDTH; Height = BUFFER_HEIGHT; };
sampler Before_sampler { Texture = Before; };


/*-------------.
| :: Effect :: |
'-------------*/

float4 PS_Before(float4 pos : SV_Position, float2 texcoord : TEXCOORD) : SV_Target
{
    return tex2D(ReShade::BackBuffer, texcoord);
}

float4 PS_After(float4 pos : SV_Position, float2 texcoord : TEXCOORD) : SV_Target
{
    float4 color; 

    // -- Vertical 75/25 split --
    [branch] if (splitscreen_mode == 0)
        color = (texcoord.x < 0.692 ) ? tex2D(ReShade::BackBuffer, texcoord) : tex2D(Before_sampler, texcoord);

    // -- Vertical 0.79/0.21 split --
    [branch] if (splitscreen_mode == 1)
	    color = (texcoord.x < 0.79 ) ? tex2D(ReShade::BackBuffer, texcoord) : tex2D(Before_sampler, texcoord);

    return color;
}


/*-----------------.
| :: Techniques :: |
'-----------------*/

technique Before
<
	ui_label = "屏幕分离Before";
>
{
    pass
    {
        VertexShader = PostProcessVS;
        PixelShader = PS_Before;
        RenderTarget = Before;
    }
}

technique After
<
	ui_label = "屏幕分离After";
>
{
    pass
    {
        VertexShader = PostProcessVS;
        PixelShader = PS_After;
    }
}
