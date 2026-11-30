#include "artic_reshade.h"
#include <windows.h>
#include <atomic>
#include <QCoreApplication>
#include <QDir>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>
#include <QSettings>
#include "common/file_util.h"
#include "common/settings.h"
#include "common/logging/log.h"
#include "reshade_sdk/reshade_events.hpp"

namespace ArticReShade {
static QString ConfigDir() {
    return QString::fromStdString(FileUtil::GetUserPath(FileUtil::UserPath::ConfigDir));
}
static QString SettingsPath() { return QDir(ConfigDir()).filePath(QStringLiteral("artic-graphics.ini")); }
bool Enabled() { return QSettings(SettingsPath(), QSettings::IniFormat).value("Vulkan/ReShade",false).toBool(); }
void SetEnabled(bool value) { QSettings(SettingsPath(), QSettings::IniFormat).setValue("Vulkan/ReShade",value); }
static std::atomic<unsigned> layout{0};
void LayoutChanged() {
    auto mode=Settings::values.layout_option.GetValue();
    layout.store(mode==Settings::LayoutOption::SideScreen ? 1 :
                 mode==Settings::LayoutOption::LargeScreen ? 2 :
                 mode==Settings::LayoutOption::CenteredStack ? 4 : 3);
}
static QByteArray paths[5];
static void Present(reshade::api::effect_runtime* runtime) {
    static constexpr uint8_t key[16]={0x19,0xb8,0x23,0xaf,0x72,0x42,0x48,0x30,0x81,0x92,0x35,0xb2,0x76,0xc8,0xcd,0x11};
    const unsigned next=layout.load();
    uint64_t last=0;
    runtime->get_private_data(key,&last);
    if (!next || last==next) return;
    // Switching saves the outgoing preset. Wait for effect compilation before
    // allowing a switch, and never save/reload an already-selected preset.
    bool ready=false;
    runtime->enumerate_techniques(nullptr,[&](auto*,auto){ready=true;});
    if (!ready) return;
    char current[32768]{};
    runtime->get_current_preset_path(current);
    const QDir base(QCoreApplication::applicationDirPath());
    const auto existing=QFileInfo(base,QString::fromUtf8(current)).canonicalFilePath();
    const auto target=QFileInfo(QString::fromUtf8(paths[next])).canonicalFilePath();
    runtime->set_private_data(key,next);
    if (!target.isEmpty() && existing.compare(target,Qt::CaseInsensitive)==0) return;
    runtime->set_current_preset_path(paths[next].constData());
    LOG_INFO(Frontend,"Artic ReShade selected preset {}",paths[next].constData());
}
bool Prepare() {
    const QDir base(QCoreApplication::applicationDirPath());
    const QString lib=base.filePath(QStringLiteral("ReShade64.dll"));
    if(!QFileInfo::exists(lib)) return false;
    const QString dir=QDir(ConfigDir()).filePath(QStringLiteral("artic-vulkan"));
    if(!QDir().mkpath(dir)) return false;
    QJsonObject layer{{QStringLiteral("name"),QStringLiteral("VK_LAYER_CITRA_portable_reshade")},{QStringLiteral("type"),QStringLiteral("GLOBAL")},
                      {QStringLiteral("library_path"),QDir::toNativeSeparators(lib)},{QStringLiteral("api_version"),QStringLiteral("1.3.0")},
                      {QStringLiteral("implementation_version"),QStringLiteral("1")},{QStringLiteral("description"),QStringLiteral("Citra portable ReShade")}};
    QSaveFile manifest(QDir(dir).filePath(QStringLiteral("layer.json")));
    auto json=QJsonDocument(QJsonObject{{QStringLiteral("file_format_version"),QStringLiteral("1.0.0")},{QStringLiteral("layer"),layer}}).toJson();
    if(!manifest.open(QIODevice::WriteOnly) || manifest.write(json)!=json.size() || !manifest.commit()) return false;
    paths[1]=base.filePath(QStringLiteral("reshade-shaders/Side by Side - Black 3DS.ini")).toUtf8();
    paths[2]=base.filePath(QString::fromUtf8(u8"reshade-shaders/Frame [3DS][黑色][大屏反射边框]柔化像素.ini")).toUtf8();
    paths[4]=base.filePath(QStringLiteral("reshade-shaders/Centered Stack.ini")).toUtf8();
    paths[3]=QDir(dir).filePath(QStringLiteral("Plain.ini")).toUtf8();
    if(!QFileInfo::exists(QString::fromUtf8(paths[1])) || !QFileInfo::exists(QString::fromUtf8(paths[2]))) return false;
    QFile plain(QString::fromUtf8(paths[3]));
    if(!plain.exists() && (!plain.open(QIODevice::WriteOnly) || plain.write("Techniques=\n")<0)) return false;
    LayoutChanged();
    // Pick the initial preset before Vulkan creates its first swapchain.
    // Keep ReShade's UTF-8 preset paths and unrelated INI keys byte-for-byte.
    QFile config(base.filePath(QStringLiteral("ReShade.ini")));
    if (!config.open(QIODevice::ReadOnly)) return false;
    auto lines=config.readAll().split('\n');
    config.close();
    bool found=false;
    for (auto& line : lines) {
        if (!line.startsWith("PresetPath=")) continue;
        line="PresetPath="+base.relativeFilePath(QString::fromUtf8(paths[layout.load()])).toUtf8();
        found=true;
        break;
    }
    if (!found) return false;
    QSaveFile output(config.fileName());
    auto content=lines.join('\n');
    if (!output.open(QIODevice::WriteOnly) || output.write(content)!=content.size() || !output.commit())
        return false;
    LOG_INFO(Frontend,"Azahar ReShade startup preset {}",paths[layout.load()].constData());
    return true;
}
void Attach() {
    static bool registered=false;
    if(registered) return;
    auto mod=GetModuleHandleW(L"ReShade64.dll");
    if(!mod) { LOG_ERROR(Frontend,"Vulkan did not load ReShade64.dll"); return; }
    auto reg=reinterpret_cast<bool(*)(HMODULE,uint32_t)>(GetProcAddress(mod,"ReShadeRegisterAddon"));
    auto event=reinterpret_cast<void(*)(reshade::addon_event,void*)>(GetProcAddress(mod,"ReShadeRegisterEvent"));
    if(!reg || !event || !reg(GetModuleHandleW(nullptr),20)) { LOG_ERROR(Frontend,"ReShade layout callback registration failed"); return; }
    // Keep the registered API valid across destruction/recreation of Vulkan devices.
    HMODULE pinned{};
    GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_PIN,L"ReShade64.dll",&pinned);
    event(reshade::addon_event::reshade_present,reinterpret_cast<void*>(&Present));
    registered=true;
}
}
