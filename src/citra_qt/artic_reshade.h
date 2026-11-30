#pragma once
#include <QString>
namespace ArticReShade {
bool Enabled();
void SetEnabled(bool enabled);
bool Prepare();
void Attach();
void LayoutChanged();
}
