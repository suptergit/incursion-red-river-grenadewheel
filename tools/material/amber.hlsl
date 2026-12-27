// Display-referred SDR pass. Evaluate distance to the projected centreline
// in output pixels, independently of the resolution and jitter of the depth buffer.
float3 scene = GWScene.rgb;
float2 uv = GetViewportUV(Parameters);
float2 size = GetSceneTextureViewSize(PPI_PostProcessInput0).xy;
float unit = size.y / 1440.0;
float2 screen = uv*size;
struct GWProjector {
    float3 project(float3 world, float2 viewport) {
        float3 relative = (world+ResolvedView.PreViewTranslation.High)+ResolvedView.PreViewTranslation.Low;
        float4 viewPos = mul(float4(relative,1), ResolvedView.TranslatedWorldToView);
        float4 clip = mul(viewPos, ResolvedView.ViewToClipNoAA);
        return float3((clip.xy/max(1.0,clip.w)*float2(0.5,-0.5)+0.5)*viewport,clip.w);
    }
};
GWProjector camera;
float3 pts[25] = {GWPath00,GWPath01,GWPath02,GWPath03,GWPath04,GWPath05,
    GWPath06,GWPath07,GWPath08,GWPath09,GWPath10,GWPath11,GWPath12,GWPath13,
    GWPath14,GWPath15,GWPath16,GWPath17,GWPath18,GWPath19,GWPath20,GWPath21,
    GWPath22,GWPath23,GWPath24};

// Early out in the rest of the frame. The margin covers the sampled arc's
// extrema between the coarse anchors plus the marker's entire halo.
float2 lo = size, hi = 0;
[unroll] for (int k=0; k<=24; k+=4) {
    float2 xy = camera.project(pts[k],size).xy;
    lo = min(lo,xy);
    hi = max(hi,xy);
}
float2 margin = (hi-lo)*0.12 + 44.0*unit + 2.0;
[branch] if (any(screen < lo-margin) || any(screen > hi+margin)) return scene;

// Form the union of round-ended segments. Blend once even in a tight bend.
// Only the depth comparison uses the jittered projection of the 3D scene.
float2 jitter = ResolvedView.TemporalAAJitter.xy * float2(0.5,-0.5);
float2 depthUV = ClampSceneTextureUV(ViewportUVToSceneTextureUV(uv+jitter,PPI_SceneDepth),PPI_SceneDepth);
float sceneZ = SceneTextureLookup(depthUV,PPI_SceneDepth,false).r;
float3 a = camera.project(pts[0],size);
float d2 = 1e9, along = 0;
[unroll] for (int i=1;i<=24;++i) {
    float3 b = camera.project(pts[i],size);
    float2 ab = b.xy-a.xy;
    float t = saturate(dot(screen-a.xy,ab)/max(dot(ab,ab),0.00001));
    float2 delta = screen - (a.xy + t*ab);
    float D = dot(delta,delta);
    float z = a.z*b.z/max(lerp(b.z,a.z,t),0.001);
    if (D < d2 && min(a.z,b.z)>1 && z <= sceneZ+1.0) {
        d2 = D;
        along = (i-1+t)/24.0;
    }
    a = b;
}
float r = length(screen-a.xy)/unit;
float marker = 0;
[branch] if (GWShow>0.5 && r<32 && a.z>1 && all(a.xy>=0) && all(a.xy<size)) {
    float2 q = ClampSceneTextureUV(ViewportUVToSceneTextureUV(a.xy/size+jitter,PPI_SceneDepth),PPI_SceneDepth);
    float pointZ = SceneTextureLookup(q,PPI_SceneDepth,false).r;
    marker = (1-smoothstep(2.0,5.0,a.z-pointZ))*(1-smoothstep(3.0,max(8.0,a.z*0.04),a.z-sceneZ));
}
float radius = max(0.85,unit*(lerp(3.35,1.35,along) + 2.01*(1.0-smoothstep(0.0,0.40,along))));
float dist = sqrt(d2);
[branch] if (dist > radius*4.5 && marker==0) return scene;

// Spatially average the background. Keep a saturated orange core against sky
// and use warmer highlights in shadow, without switching palettes at a threshold.
float3 avg = scene*0.16;
[unroll] for (int j=0; j<12; ++j) {
    float theta = j*2.39996323;
    float2 tap = uv + float2(cos(theta),sin(theta))*sqrt(j+1.0)*4.0*unit/size;
    float2 q = ClampSceneTextureUV(ViewportUVToSceneTextureUV(tap,PPI_PostProcessInput0),PPI_PostProcessInput0);
    avg += SceneTextureLookup(q,PPI_PostProcessInput0,true).rgb*0.07;
}
float light = smoothstep(0.13,0.93,dot(avg,float3(0.2126,0.7152,0.0722)));
float3 amber = lerp(float3(1,0.62,0.16),float3(0.94,0.39,0.025),light);
float u = dist/radius;
float feather = max(0.56,0.70/radius);
float body = 1-smoothstep(0.91-feather,0.91+feather,u);
float glow = 0.30*exp(-0.49*u*u) + 0.095*exp(-0.21*u*u);
float3 core = lerp(amber,float3(1,0.83,0.42),0.53*(1-light)*exp(-2.6*u*u));
float3 color = lerp(scene,amber,glow);
color = lerp(color,core,body*0.99);

// Muted orange with a luminance edge, using the night-vision image as reference.
if (GWNightVision > 0.5) {
    float background = dot(avg,float3(0.2126,0.7152,0.0722));
    float edgeLight = lerp(0.06,0.9,1-smoothstep(0.24,0.56,background));
    float coreLight = lerp(0.73,0.40,smoothstep(0.14,0.86,background));
    float3 mutedAmber = saturate(coreLight * (float3(1,1,1) + float3(0.17,-0.01,-0.15)));
    float edge = 1-smoothstep(0.88,1.43,u);
    float3 nightColor = lerp(scene,edgeLight.xxx,edge*0.40);
    nightColor = lerp(nightColor,mutedAmber,body*0.90);
    float impactCoverage = marker*(1-smoothstep(0.7,2.4,r));
    return lerp(nightColor,mutedAmber,impactCoverage);
}

// A pin of light and a continuous falloff, with no solid outer disc.
float aura = marker*(0.47*exp(-r*r/25.0)+0.21*exp(-r*r/176.0));
color = lerp(color,amber,aura);
float spark = marker*(1-smoothstep(0.65,2.25,r));
return lerp(color,float3(1,0.89,0.53),spark);
