// "Restore" item (.mrimg) for the new Windows 11 context menu.
// Runs: "C:\Program Files\Macrium\Reflect\ReflectBin.exe" /r "file.mrimg"
// Created by lokisaus (@lokisaus) and Claude (Anthropic)
#define UNICODE
#define _UNICODE
#define WIN32_LEAN_AND_MEAN
#include <initguid.h>
#include <windows.h>
#include <shellapi.h>
#include <shobjidl.h>
#include <shlobj.h>
#include <shlwapi.h>
#include <shlguid.h>
#include <shldisp.h>
#include <exdisp.h>
#include <servprov.h>
#include <new>

// {B7C1D0A4-5E0B-4B52-9A3E-6D2F8C4E1A77}
static const GUID CLSID_Restore =
    {0xb7c1d0a4,0x5e0b,0x4b52,{0x9a,0x3e,0x6d,0x2f,0x8c,0x4e,0x1a,0x77}};
static LONG g_refs = 0;

static bool FindReflect(wchar_t (&exe)[MAX_PATH]) {
    PWSTR pf = nullptr;
    if (FAILED(SHGetKnownFolderPath(FOLDERID_ProgramFiles, 0, nullptr, &pf))) return false;
    bool ok = false;
    const wchar_t* names[] = {L"ReflectBin.exe", L"reflect.exe"};
    for (auto n : names) {
        if (lstrlenW(pf) > 200) break;
        wsprintfW(exe, L"%s\\Macrium\\Reflect\\%s", pf, n);
        if (GetFileAttributesW(exe) != INVALID_FILE_ATTRIBUTES) { ok = true; break; }
    }
    CoTaskMemFree(pf);
    return ok;
}

// Asks Explorer itself to open the program, so that Macrium runs outside
// the package context (no registry/AppData virtualization).
static HRESULT RunViaExplorer(PCWSTR exe, PCWSTR args) {
    IShellWindows* sw = nullptr; IDispatch* d = nullptr; IServiceProvider* sp = nullptr;
    IShellBrowser* sb = nullptr; IShellView* sv = nullptr; IDispatch* bg = nullptr;
    IShellFolderViewDual* fv = nullptr; IDispatch* app = nullptr; IShellDispatch2* sd = nullptr;
    VARIANT loc, empty; VariantInit(&loc); VariantInit(&empty);
    loc.vt = VT_I4; loc.lVal = CSIDL_DESKTOP;
    long hwnd = 0;
    HRESULT hr = CoCreateInstance(CLSID_ShellWindows, nullptr, CLSCTX_LOCAL_SERVER, IID_PPV_ARGS(&sw));
    if (SUCCEEDED(hr)) hr = sw->FindWindowSW(&loc, &empty, SWC_DESKTOP, &hwnd, SWFO_NEEDDISPATCH, &d);
    if (hr == S_FALSE || (SUCCEEDED(hr) && !d)) hr = E_FAIL;
    if (SUCCEEDED(hr)) hr = d->QueryInterface(IID_PPV_ARGS(&sp));
    if (SUCCEEDED(hr)) hr = sp->QueryService(SID_STopLevelBrowser, IID_PPV_ARGS(&sb));
    if (SUCCEEDED(hr)) hr = sb->QueryActiveShellView(&sv);
    if (SUCCEEDED(hr)) hr = sv->GetItemObject(SVGIO_BACKGROUND, IID_PPV_ARGS(&bg));
    if (SUCCEEDED(hr)) hr = bg->QueryInterface(IID_PPV_ARGS(&fv));
    if (SUCCEEDED(hr)) hr = fv->get_Application(&app);
    if (SUCCEEDED(hr)) hr = app->QueryInterface(IID_PPV_ARGS(&sd));
    if (SUCCEEDED(hr)) {
        AllowSetForegroundWindow(ASFW_ANY);
        BSTR f = SysAllocString(exe);
        VARIANT a, dir, op, show;
        VariantInit(&a); VariantInit(&dir); VariantInit(&op); VariantInit(&show);
        a.vt = VT_BSTR; a.bstrVal = SysAllocString(args);
        show.vt = VT_I4; show.lVal = SW_SHOWNORMAL;
        hr = (f && a.bstrVal) ? sd->ShellExecute(f, a, dir, op, show) : E_OUTOFMEMORY;
        SysFreeString(f); VariantClear(&a);
    }
    IUnknown* all[] = {sd, app, fv, bg, sv, sb, sp, d, sw};
    for (auto p : all) if (p) p->Release();
    return hr;
}

class Command final : public IExplorerCommand {
    LONG m_ref = 1;
public:
    Command() { InterlockedIncrement(&g_refs); }
    ~Command() { InterlockedDecrement(&g_refs); }
    STDMETHODIMP QueryInterface(REFIID r, void** o) override {
        if (!o) return E_POINTER;
        if (IsEqualIID(r, IID_IUnknown) || IsEqualIID(r, __uuidof(IExplorerCommand))) {
            *o = static_cast<IExplorerCommand*>(this); AddRef(); return S_OK;
        }
        *o = nullptr; return E_NOINTERFACE;
    }
    STDMETHODIMP_(ULONG) AddRef() override { return InterlockedIncrement(&m_ref); }
    STDMETHODIMP_(ULONG) Release() override {
        LONG c = InterlockedDecrement(&m_ref); if (!c) delete this; return c;
    }
    STDMETHODIMP GetTitle(IShellItemArray*, LPWSTR* s) override { return SHStrDupW(L"Restore", s); }
    STDMETHODIMP GetIcon(IShellItemArray*, LPWSTR* s) override {
        *s = nullptr;
        wchar_t exe[MAX_PATH], icon[MAX_PATH + 8];
        if (!FindReflect(exe)) return E_NOTIMPL;
        wsprintfW(icon, L"%s,0", exe);
        return SHStrDupW(icon, s);
    }
    STDMETHODIMP GetToolTip(IShellItemArray*, LPWSTR* s) override { *s = nullptr; return E_NOTIMPL; }
    STDMETHODIMP GetCanonicalName(GUID* g) override { *g = CLSID_Restore; return S_OK; }
    STDMETHODIMP GetState(IShellItemArray* a, BOOL, EXPCMDSTATE* st) override {
        DWORD n = 0; wchar_t exe[MAX_PATH];
        if (a) a->GetCount(&n);
        *st = (n > 1 || !FindReflect(exe)) ? ECS_HIDDEN : ECS_ENABLED;
        return S_OK;
    }
    STDMETHODIMP Invoke(IShellItemArray* a, IBindCtx*) override {
        if (!a) return E_INVALIDARG;
        wchar_t exe[MAX_PATH];
        if (!FindReflect(exe)) return HRESULT_FROM_WIN32(ERROR_FILE_NOT_FOUND);
        IShellItem* it = nullptr; PWSTR path = nullptr;
        HRESULT hr = a->GetItemAt(0, &it);
        if (FAILED(hr)) return hr;
        hr = it->GetDisplayName(SIGDN_FILESYSPATH, &path);
        it->Release();
        if (FAILED(hr)) return hr;
        size_t len = lstrlenW(path) + 8;
        wchar_t* args = new (std::nothrow) wchar_t[len];
        if (!args) { CoTaskMemFree(path); return E_OUTOFMEMORY; }
        lstrcpyW(args, L"/r \""); lstrcatW(args, path); lstrcatW(args, L"\"");
        CoTaskMemFree(path);
        hr = RunViaExplorer(exe, args);
        if (FAILED(hr)) {
            SHELLEXECUTEINFOW ei = {}; ei.cbSize = sizeof ei;
            ei.fMask = SEE_MASK_NOASYNC; ei.lpFile = exe; ei.lpParameters = args; ei.nShow = SW_SHOWNORMAL;
            hr = ShellExecuteExW(&ei) ? S_OK : HRESULT_FROM_WIN32(GetLastError());
        }
        delete[] args;
        return hr;
    }
    STDMETHODIMP GetFlags(EXPCMDFLAGS* f) override { *f = ECF_DEFAULT; return S_OK; }
    STDMETHODIMP EnumSubCommands(IEnumExplorerCommand** e) override { *e = nullptr; return E_NOTIMPL; }
};

class Factory final : public IClassFactory {
public:
    STDMETHODIMP QueryInterface(REFIID r, void** o) override {
        if (!o) return E_POINTER;
        if (IsEqualIID(r, IID_IUnknown) || IsEqualIID(r, IID_IClassFactory)) { *o = this; return S_OK; }
        *o = nullptr; return E_NOINTERFACE;
    }
    STDMETHODIMP_(ULONG) AddRef() override { return 2; }
    STDMETHODIMP_(ULONG) Release() override { return 1; }
    STDMETHODIMP CreateInstance(IUnknown* outer, REFIID r, void** o) override {
        if (!o) return E_POINTER;
        *o = nullptr;
        if (outer) return CLASS_E_NOAGGREGATION;
        auto* c = new (std::nothrow) Command;
        if (!c) return E_OUTOFMEMORY;
        HRESULT hr = c->QueryInterface(r, o); c->Release(); return hr;
    }
    STDMETHODIMP LockServer(BOOL l) override {
        l ? InterlockedIncrement(&g_refs) : InterlockedDecrement(&g_refs); return S_OK;
    }
};
static Factory g_factory;

STDAPI DllGetClassObject(REFCLSID c, REFIID r, void** o) {
    if (!o) return E_POINTER;
    *o = nullptr;
    return IsEqualCLSID(c, CLSID_Restore) ? g_factory.QueryInterface(r, o) : CLASS_E_CLASSNOTAVAILABLE;
}
STDAPI DllCanUnloadNow() { return g_refs ? S_FALSE : S_OK; }
