"""Tabs as dots: filled for the one you are in, a ring for the rest. Red when a bell rang there."""
from kitty.fast_data_types import Screen
from kitty.tab_bar import DrawData, ExtraData, TabBarData, as_rgb


def draw_tab(draw_data: DrawData, screen: Screen, tab: TabBarData, before: int, max_tab_length: int,
             index: int, is_last: bool, extra_data: ExtraData) -> int:
    ink = screen.cursor.fg
    title = tab.title.rsplit("/", 1)[-1] or "/"
    room = max(1, max_tab_length - 5)
    if len(title) > room:
        title = title[:room - 1] + "…"
    screen.draw("  ")
    if tab.needs_attention:
        screen.cursor.fg = as_rgb(0xE5484D)
    screen.draw("●" if tab.is_active or tab.needs_attention else "○")
    screen.cursor.fg = ink
    screen.draw(" " + title + " ")
    end = screen.cursor.x
    if is_last and not extra_data.for_layout:      # the row runs out in dots
        screen.cursor.fg = as_rgb(0x707070)
        while screen.cursor.x < screen.columns - 3:
            screen.draw(" ·")
    return end
