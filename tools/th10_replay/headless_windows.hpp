// Windows 原生回放仅创建 NULLREF 设备，保留资源、时钟和逻辑更新。
// 直接委托给系统的 COM 对象，避免 Wine 专用的接口表副本影响原生运行。
// 键盘只用于选录像、快进，实战输入由游戏内录像管理器读取。
typedef IDirect3D9 *(WINAPI *Create9)(UINT);
static Create9 realCreate9 = nullptr;
struct WrapperIDirect3D9 : public IDirect3D9 {
    IDirect3D9 *original;
    explicit WrapperIDirect3D9(IDirect3D9 *p) : original(p) {}
    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID a0, void **a1) override {
        return original->QueryInterface(a0, a1);
    }
    ULONG STDMETHODCALLTYPE AddRef() override { return original->AddRef(); }
    ULONG STDMETHODCALLTYPE Release() override {
        auto n = original->Release();
        if (!n)
            delete this;
        return n;
    }
    HRESULT STDMETHODCALLTYPE RegisterSoftwareDevice(void *a0) override {
        return original->RegisterSoftwareDevice(a0);
    }
    UINT STDMETHODCALLTYPE GetAdapterCount() override { return original->GetAdapterCount(); }
    HRESULT STDMETHODCALLTYPE GetAdapterIdentifier(UINT a0, DWORD a1, D3DADAPTER_IDENTIFIER9 *a2) override {
        return original->GetAdapterIdentifier(a0, a1, a2);
    }
    UINT STDMETHODCALLTYPE GetAdapterModeCount(UINT a0, D3DFORMAT a1) override {
        return original->GetAdapterModeCount(a0, a1);
    }
    HRESULT STDMETHODCALLTYPE EnumAdapterModes(UINT a0, D3DFORMAT a1, UINT a2, D3DDISPLAYMODE *a3) override {
        return original->EnumAdapterModes(a0, a1, a2, a3);
    }
    HRESULT STDMETHODCALLTYPE GetAdapterDisplayMode(UINT a0, D3DDISPLAYMODE *a1) override {
        return original->GetAdapterDisplayMode(a0, a1);
    }
    HRESULT STDMETHODCALLTYPE CheckDeviceType(UINT a0, D3DDEVTYPE a1, D3DFORMAT a2, D3DFORMAT a3,
                                              BOOL a4) override {
        return original->CheckDeviceType(a0, a1, a2, a3, a4);
    }
    HRESULT STDMETHODCALLTYPE CheckDeviceFormat(UINT a0, D3DDEVTYPE a1, D3DFORMAT a2, DWORD a3,
                                                D3DRESOURCETYPE a4, D3DFORMAT a5) override {
        return original->CheckDeviceFormat(a0, a1, a2, a3, a4, a5);
    }
    HRESULT STDMETHODCALLTYPE CheckDeviceMultiSampleType(UINT a0, D3DDEVTYPE a1, D3DFORMAT a2, BOOL a3,
                                                         D3DMULTISAMPLE_TYPE a4, DWORD *a5) override {
        return original->CheckDeviceMultiSampleType(a0, a1, a2, a3, a4, a5);
    }
    HRESULT STDMETHODCALLTYPE CheckDepthStencilMatch(UINT a0, D3DDEVTYPE a1, D3DFORMAT a2, D3DFORMAT a3,
                                                     D3DFORMAT a4) override {
        return original->CheckDepthStencilMatch(a0, a1, a2, a3, a4);
    }
    HRESULT STDMETHODCALLTYPE CheckDeviceFormatConversion(UINT a0, D3DDEVTYPE a1, D3DFORMAT a2,
                                                          D3DFORMAT a3) override {
        return original->CheckDeviceFormatConversion(a0, a1, a2, a3);
    }
    HRESULT STDMETHODCALLTYPE GetDeviceCaps(UINT a0, D3DDEVTYPE a1, D3DCAPS9 *a2) override {
        return original->GetDeviceCaps(a0, a1, a2);
    }
    HMONITOR STDMETHODCALLTYPE GetAdapterMonitor(UINT a0) override { return original->GetAdapterMonitor(a0); }
    HRESULT STDMETHODCALLTYPE CreateDevice(UINT a0, D3DDEVTYPE a1, HWND a2, DWORD a3, D3DPRESENT_PARAMETERS *a4,
                                           IDirect3DDevice9 **a5) override {
        a4->Windowed = TRUE;
        a4->FullScreen_RefreshRateInHz = 0;
        a4->PresentationInterval = D3DPRESENT_INTERVAL_IMMEDIATE;
        auto hr =
            original->CreateDevice(a0, D3DDEVTYPE_NULLREF, a2, D3DCREATE_SOFTWARE_VERTEXPROCESSING, a4, a5);
        if (SUCCEEDED(hr))
            ShowWindow(a2, SW_HIDE);
        event("null_device", hr, IsWindowVisible(a2));
        return hr;
    }
};
static IDirect3D9 *WINAPI create9(UINT sdk) {
    auto *d = realCreate9(sdk);
    return d ? new WrapperIDirect3D9(d) : nullptr;
}
typedef HRESULT(WINAPI *InputCreate)(HINSTANCE, DWORD, REFIID, LPVOID *, LPUNKNOWN);
static InputCreate realInput = nullptr;
static HRESULT WINAPI inputState(IDirectInputDevice8A *, DWORD size, LPVOID out) {
    BYTE vk[256];
    keyboard(vk);
    memset(out, 0, size);
    auto *d = (BYTE *)out;
    const int mapping[][2] = {
        {'Z', DIK_Z}, {VK_DOWN, DIK_DOWN}, {VK_ESCAPE, DIK_ESCAPE}, {VK_CONTROL, DIK_LCONTROL}};
    for (auto &m : mapping)
        if ((DWORD)m[1] < size)
            d[m[1]] = vk[m[0]];
    if (vk['Z'] || vk[VK_DOWN])
        event("key_packet", size, d[DIK_DOWN], field<unsigned>(0x474e30));
    return DI_OK;
}
struct WrapperIDirectInputDevice8A : public IDirectInputDevice8A {
    IDirectInputDevice8A *original;
    explicit WrapperIDirectInputDevice8A(IDirectInputDevice8A *p) : original(p) {}
    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID a0, void **a1) override {
        return original->QueryInterface(a0, a1);
    }
    ULONG STDMETHODCALLTYPE AddRef() override { return original->AddRef(); }
    ULONG STDMETHODCALLTYPE Release() override {
        auto n = original->Release();
        if (!n)
            delete this;
        return n;
    }
    HRESULT STDMETHODCALLTYPE GetCapabilities(LPDIDEVCAPS a0) override { return original->GetCapabilities(a0); }
    HRESULT STDMETHODCALLTYPE EnumObjects(LPDIENUMDEVICEOBJECTSCALLBACKA a0, LPVOID a1, DWORD a2) override {
        return original->EnumObjects(a0, a1, a2);
    }
    HRESULT STDMETHODCALLTYPE GetProperty(REFGUID a0, LPDIPROPHEADER a1) override {
        return original->GetProperty(a0, a1);
    }
    HRESULT STDMETHODCALLTYPE SetProperty(REFGUID a0, LPCDIPROPHEADER a1) override {
        return original->SetProperty(a0, a1);
    }
    HRESULT STDMETHODCALLTYPE Acquire() override { return DI_OK; }
    HRESULT STDMETHODCALLTYPE Unacquire() override { return original->Unacquire(); }
    HRESULT STDMETHODCALLTYPE GetDeviceState(DWORD a0, LPVOID a1) override {
        return inputState(original, a0, a1);
    }
    HRESULT STDMETHODCALLTYPE GetDeviceData(DWORD a0, LPDIDEVICEOBJECTDATA a1, LPDWORD a2, DWORD a3) override {
        return original->GetDeviceData(a0, a1, a2, a3);
    }
    HRESULT STDMETHODCALLTYPE SetDataFormat(LPCDIDATAFORMAT a0) override { return original->SetDataFormat(a0); }
    HRESULT STDMETHODCALLTYPE SetEventNotification(HANDLE a0) override {
        return original->SetEventNotification(a0);
    }
    HRESULT STDMETHODCALLTYPE SetCooperativeLevel(HWND a0, DWORD a1) override {
        return original->SetCooperativeLevel(a0, a1);
    }
    HRESULT STDMETHODCALLTYPE GetObjectInfo(LPDIDEVICEOBJECTINSTANCEA a0, DWORD a1, DWORD a2) override {
        return original->GetObjectInfo(a0, a1, a2);
    }
    HRESULT STDMETHODCALLTYPE GetDeviceInfo(LPDIDEVICEINSTANCEA a0) override {
        return original->GetDeviceInfo(a0);
    }
    HRESULT STDMETHODCALLTYPE RunControlPanel(HWND a0, DWORD a1) override {
        return original->RunControlPanel(a0, a1);
    }
    HRESULT STDMETHODCALLTYPE Initialize(HINSTANCE a0, DWORD a1, REFGUID a2) override {
        return original->Initialize(a0, a1, a2);
    }
    HRESULT STDMETHODCALLTYPE CreateEffect(REFGUID a0, LPCDIEFFECT a1, LPDIRECTINPUTEFFECT *a2,
                                           LPUNKNOWN a3) override {
        return original->CreateEffect(a0, a1, a2, a3);
    }
    HRESULT STDMETHODCALLTYPE EnumEffects(LPDIENUMEFFECTSCALLBACKA a0, LPVOID a1, DWORD a2) override {
        return original->EnumEffects(a0, a1, a2);
    }
    HRESULT STDMETHODCALLTYPE GetEffectInfo(LPDIEFFECTINFOA a0, REFGUID a1) override {
        return original->GetEffectInfo(a0, a1);
    }
    HRESULT STDMETHODCALLTYPE GetForceFeedbackState(LPDWORD a0) override {
        return original->GetForceFeedbackState(a0);
    }
    HRESULT STDMETHODCALLTYPE SendForceFeedbackCommand(DWORD a0) override {
        return original->SendForceFeedbackCommand(a0);
    }
    HRESULT STDMETHODCALLTYPE EnumCreatedEffectObjects(LPDIENUMCREATEDEFFECTOBJECTSCALLBACK a0, LPVOID a1,
                                                       DWORD a2) override {
        return original->EnumCreatedEffectObjects(a0, a1, a2);
    }
    HRESULT STDMETHODCALLTYPE Escape(LPDIEFFESCAPE a0) override { return original->Escape(a0); }
    HRESULT STDMETHODCALLTYPE Poll() override { return DI_OK; }
    HRESULT STDMETHODCALLTYPE SendDeviceData(DWORD a0, LPCDIDEVICEOBJECTDATA a1, LPDWORD a2,
                                             DWORD a3) override {
        return original->SendDeviceData(a0, a1, a2, a3);
    }
    HRESULT STDMETHODCALLTYPE EnumEffectsInFile(LPCSTR a0, LPDIENUMEFFECTSINFILECALLBACK a1, LPVOID a2,
                                                DWORD a3) override {
        return original->EnumEffectsInFile(a0, a1, a2, a3);
    }
    HRESULT STDMETHODCALLTYPE WriteEffectToFile(LPCSTR a0, DWORD a1, LPDIFILEEFFECT a2, DWORD a3) override {
        return original->WriteEffectToFile(a0, a1, a2, a3);
    }
    HRESULT STDMETHODCALLTYPE BuildActionMap(LPDIACTIONFORMATA a0, LPCSTR a1, DWORD a2) override {
        return original->BuildActionMap(a0, a1, a2);
    }
    HRESULT STDMETHODCALLTYPE SetActionMap(LPDIACTIONFORMATA a0, LPCSTR a1, DWORD a2) override {
        return original->SetActionMap(a0, a1, a2);
    }
    HRESULT STDMETHODCALLTYPE GetImageInfo(LPDIDEVICEIMAGEINFOHEADERA a0) override {
        return original->GetImageInfo(a0);
    }
};
struct WrapperIDirectInput8A : public IDirectInput8A {
    IDirectInput8A *original;
    explicit WrapperIDirectInput8A(IDirectInput8A *p) : original(p) {}
    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID a0, void **a1) override {
        return original->QueryInterface(a0, a1);
    }
    ULONG STDMETHODCALLTYPE AddRef() override { return original->AddRef(); }
    ULONG STDMETHODCALLTYPE Release() override {
        auto n = original->Release();
        if (!n)
            delete this;
        return n;
    }
    HRESULT STDMETHODCALLTYPE CreateDevice(REFGUID a0, LPDIRECTINPUTDEVICE8A *a1, LPUNKNOWN a2) override {
        auto hr = original->CreateDevice(a0, a1, a2);
        if (SUCCEEDED(hr) && IsEqualGUID(a0, GUID_SysKeyboard))
            *a1 = new WrapperIDirectInputDevice8A(*a1);
        event("input_device", hr);
        return hr;
    }
    HRESULT STDMETHODCALLTYPE EnumDevices(DWORD a0, LPDIENUMDEVICESCALLBACKA a1, LPVOID a2, DWORD a3) override {
        return original->EnumDevices(a0, a1, a2, a3);
    }
    HRESULT STDMETHODCALLTYPE GetDeviceStatus(REFGUID a0) override { return original->GetDeviceStatus(a0); }
    HRESULT STDMETHODCALLTYPE RunControlPanel(HWND a0, DWORD a1) override {
        return original->RunControlPanel(a0, a1);
    }
    HRESULT STDMETHODCALLTYPE Initialize(HINSTANCE a0, DWORD a1) override {
        return original->Initialize(a0, a1);
    }
    HRESULT STDMETHODCALLTYPE FindDevice(REFGUID a0, LPCSTR a1, LPGUID a2) override {
        return original->FindDevice(a0, a1, a2);
    }
    HRESULT STDMETHODCALLTYPE EnumDevicesBySemantics(LPCSTR a0, LPDIACTIONFORMATA a1,
                                                     LPDIENUMDEVICESBYSEMANTICSCBA a2, LPVOID a3,
                                                     DWORD a4) override {
        return original->EnumDevicesBySemantics(a0, a1, a2, a3, a4);
    }
    HRESULT STDMETHODCALLTYPE ConfigureDevices(LPDICONFIGUREDEVICESCALLBACK a0, LPDICONFIGUREDEVICESPARAMSA a1,
                                               DWORD a2, LPVOID a3) override {
        return original->ConfigureDevices(a0, a1, a2, a3);
    }
};
static HRESULT WINAPI inputCreate(HINSTANCE instance, DWORD version, REFIID iid, LPVOID *out,
                                  LPUNKNOWN unknown) {
    auto hr = realInput(instance, version, iid, out, unknown);
    if (SUCCEEDED(hr) && IsEqualGUID(iid, IID_IDirectInput8A))
        *out = new WrapperIDirectInput8A(static_cast<IDirectInput8A *>(*out));
    event("input_interface", hr);
    return hr;
}
