// Copyright 2026 The Helium Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.
//
// Mirrors the body of TabStrip::OnPaint() added by
// patches/cutefish/ui/tab-strip.patch.  chrome/browser/ui/views/tabs/tab_strip.cc
// cannot be fed to g++ -fsyntax-only outside a build (its include graph pulls in
// generated *.mojom.h / *.pb.h headers), so this checks the same statements
// against the real headers the method uses, with Tab/TabContainer declared with
// the signatures copied from chrome/browser/ui/views/tabs/tab_container.h
// ("Tab* GetTabAtModelIndex(int) const", "int GetTabCount() const") and
// ui/views/view.h ("bool GetVisible() const", "const gfx::Rect& bounds() const").
// Keep this in sync if the patch changes.

#include "cc/paint/paint_flags.h"
#include "chrome/browser/ui/layout_constants.h"
#include "ui/cutefish/cutefish_palette.h"
#include "ui/cutefish/cutefish_settings.h"
#include "ui/gfx/canvas.h"
#include "ui/gfx/geometry/insets.h"

namespace {

class Tab {
 public:
  bool GetVisible() const;
  const gfx::Rect& bounds() const;
};

class TabContainer {
 public:
  int GetTabCount() const;
  Tab* GetTabAtModelIndex(int index) const;
};

}  // namespace

void Probe(TabContainer* tab_container, gfx::Canvas* canvas) {
  if (cutefish::IsCutefishDesktop() && tab_container) {
    gfx::Rect track;
    const int tab_count = tab_container->GetTabCount();
    for (int i = 0; i < tab_count; ++i) {
      const Tab* tab = tab_container->GetTabAtModelIndex(i);
      if (!tab || !tab->GetVisible()) {
        continue;
      }
      gfx::Rect tab_shape = tab->bounds();
      tab_shape.Inset(gfx::Insets::TLBR(
          GetLayoutConstant(LayoutConstant::kTabStripPadding), 0,
          GetLayoutConstant(LayoutConstant::kTabstripToolbarOverlap), 0));
      track.Union(tab_shape);
    }
    if (!track.IsEmpty()) {
      const cutefish::Palette& palette = cutefish::GetPalette(
          cutefish::CutefishSettings::GetInstance()->IsDarkMode());
      cc::PaintFlags flags;
      flags.setAntiAlias(true);
      flags.setColor(palette.window_tab_bar_track);
      canvas->DrawRoundRect(gfx::RectF(track), track.height() / 2.0f, flags);
    }
  }
}
