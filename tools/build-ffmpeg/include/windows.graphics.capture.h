/* Compatibilité mingw-w64 11, Ubuntu 24.04.
 * L'en-tête système ne définit pas IGraphicsCaptureSession3.
 * FFmpeg 9.1 l'exige pour activer gfxcapture.
 * Interface ABI publique Windows, IsBorderRequired seulement.
 * Retirer ce fichier quand mingw-w64 12 ou plus est fourni.
 */
#ifndef ESC_WINDOWS_GRAPHICS_CAPTURE_COMPAT_H
#define ESC_WINDOWS_GRAPHICS_CAPTURE_COMPAT_H

#include_next <windows.graphics.capture.h>

#if !defined(__cplusplus) && !defined(____x_ABI_CWindows_CGraphics_CCapture_CIGraphicsCaptureSession3_INTERFACE_DEFINED__)
#define ____x_ABI_CWindows_CGraphics_CCapture_CIGraphicsCaptureSession3_INTERFACE_DEFINED__
DEFINE_GUID(IID___x_ABI_CWindows_CGraphics_CCapture_CIGraphicsCaptureSession3,
            0xf2cdd966, 0x22ae, 0x5ea1,
            0x95, 0x96, 0x3a, 0x28, 0x93, 0x44, 0xc3, 0xbe);
typedef struct __x_ABI_CWindows_CGraphics_CCapture_CIGraphicsCaptureSession3Vtbl {
    BEGIN_INTERFACE
    HRESULT (STDMETHODCALLTYPE *QueryInterface)(
        __x_ABI_CWindows_CGraphics_CCapture_CIGraphicsCaptureSession3 *This,
        REFIID riid, void **ppvObject);
    ULONG (STDMETHODCALLTYPE *AddRef)(
        __x_ABI_CWindows_CGraphics_CCapture_CIGraphicsCaptureSession3 *This);
    ULONG (STDMETHODCALLTYPE *Release)(
        __x_ABI_CWindows_CGraphics_CCapture_CIGraphicsCaptureSession3 *This);
    HRESULT (STDMETHODCALLTYPE *GetIids)(
        __x_ABI_CWindows_CGraphics_CCapture_CIGraphicsCaptureSession3 *This,
        ULONG *iidCount, IID **iids);
    HRESULT (STDMETHODCALLTYPE *GetRuntimeClassName)(
        __x_ABI_CWindows_CGraphics_CCapture_CIGraphicsCaptureSession3 *This,
        HSTRING *className);
    HRESULT (STDMETHODCALLTYPE *GetTrustLevel)(
        __x_ABI_CWindows_CGraphics_CCapture_CIGraphicsCaptureSession3 *This,
        TrustLevel *trustLevel);
    HRESULT (STDMETHODCALLTYPE *get_IsBorderRequired)(
        __x_ABI_CWindows_CGraphics_CCapture_CIGraphicsCaptureSession3 *This,
        boolean *value);
    HRESULT (STDMETHODCALLTYPE *put_IsBorderRequired)(
        __x_ABI_CWindows_CGraphics_CCapture_CIGraphicsCaptureSession3 *This,
        boolean value);
    END_INTERFACE
} __x_ABI_CWindows_CGraphics_CCapture_CIGraphicsCaptureSession3Vtbl;
interface __x_ABI_CWindows_CGraphics_CCapture_CIGraphicsCaptureSession3 {
    CONST_VTBL __x_ABI_CWindows_CGraphics_CCapture_CIGraphicsCaptureSession3Vtbl *lpVtbl;
};
#endif

#if defined(__cplusplus) && !defined(____x_ABI_CWindows_CGraphics_CCapture_CIGraphicsCaptureSession3_INTERFACE_DEFINED__)
#define ____x_ABI_CWindows_CGraphics_CCapture_CIGraphicsCaptureSession3_INTERFACE_DEFINED__
namespace ABI {
namespace Windows {
namespace Graphics {
namespace Capture {
MIDL_INTERFACE("f2cdd966-22ae-5ea1-9596-3a289344c3be")
IGraphicsCaptureSession3 : public IInspectable
{
    virtual HRESULT STDMETHODCALLTYPE get_IsBorderRequired(boolean *value) = 0;
    virtual HRESULT STDMETHODCALLTYPE put_IsBorderRequired(boolean value) = 0;
};
} /* namespace Capture */
} /* namespace Graphics */
} /* namespace Windows */
} /* namespace ABI */
#ifdef __CRT_UUID_DECL
__CRT_UUID_DECL(ABI::Windows::Graphics::Capture::IGraphicsCaptureSession3,
                0xf2cdd966, 0x22ae, 0x5ea1,
                0x95, 0x96, 0x3a, 0x28, 0x93, 0x44, 0xc3, 0xbe)
#endif
#endif

#endif /* ESC_WINDOWS_GRAPHICS_CAPTURE_COMPAT_H */
