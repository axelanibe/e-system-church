/* IGraphicsCaptureItemInterop, interface ABI publique Windows.
 * En-tête absent de mingw-w64 11.0.1, Ubuntu 24.04 du runner CI.
 * Ajouté dans mingw-w64 12. Sans lui, configure FFmpeg désactive
 * silencieusement le filtre gfxcapture malgré --enable-filter.
 * Retirer ce fichier quand le runner fournit mingw-w64 12 ou plus.
 */
#ifndef WINDOWS_GRAPHICS_CAPTURE_INTEROP_H
#define WINDOWS_GRAPHICS_CAPTURE_INTEROP_H

#include <windows.h>
#include <ole2.h>
#include <windows.graphics.capture.h>

#ifdef __cplusplus
extern "C" {
#endif

#ifndef __IGraphicsCaptureItemInterop_INTERFACE_DEFINED__
#define __IGraphicsCaptureItemInterop_INTERFACE_DEFINED__

DEFINE_GUID(IID_IGraphicsCaptureItemInterop,
            0x3628e81b, 0x3cac, 0x4c60,
            0xb7, 0xf4, 0x23, 0xce, 0x0e, 0x0c, 0x33, 0x56);

#if defined(__cplusplus) && !defined(CINTERFACE)
MIDL_INTERFACE("3628e81b-3cac-4c60-b7f4-23ce0e0c3356")
IGraphicsCaptureItemInterop : public IUnknown
{
    virtual HRESULT STDMETHODCALLTYPE CreateForWindow(
        HWND window, REFIID iid, void **result) = 0;
    virtual HRESULT STDMETHODCALLTYPE CreateForMonitor(
        HMONITOR monitor, REFIID iid, void **result) = 0;
};
#ifdef __CRT_UUID_DECL
__CRT_UUID_DECL(IGraphicsCaptureItemInterop,
                0x3628e81b, 0x3cac, 0x4c60,
                0xb7, 0xf4, 0x23, 0xce, 0x0e, 0x0c, 0x33, 0x56)
#endif
#else
typedef struct IGraphicsCaptureItemInteropVtbl {
    BEGIN_INTERFACE
    HRESULT (STDMETHODCALLTYPE *QueryInterface)(
        struct IGraphicsCaptureItemInterop *This,
        REFIID riid, void **ppvObject);
    ULONG (STDMETHODCALLTYPE *AddRef)(
        struct IGraphicsCaptureItemInterop *This);
    ULONG (STDMETHODCALLTYPE *Release)(
        struct IGraphicsCaptureItemInterop *This);
    HRESULT (STDMETHODCALLTYPE *CreateForWindow)(
        struct IGraphicsCaptureItemInterop *This,
        HWND window, REFIID iid, void **result);
    HRESULT (STDMETHODCALLTYPE *CreateForMonitor)(
        struct IGraphicsCaptureItemInterop *This,
        HMONITOR monitor, REFIID iid, void **result);
    END_INTERFACE
} IGraphicsCaptureItemInteropVtbl;

typedef struct IGraphicsCaptureItemInterop {
    CONST_VTBL IGraphicsCaptureItemInteropVtbl *lpVtbl;
} IGraphicsCaptureItemInterop;
#endif

#endif /* __IGraphicsCaptureItemInterop_INTERFACE_DEFINED__ */

#ifdef __cplusplus
}
#endif

#endif /* WINDOWS_GRAPHICS_CAPTURE_INTEROP_H */
