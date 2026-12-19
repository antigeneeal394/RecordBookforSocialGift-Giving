/**
 * 新中式礼簿视觉规范常量（朱砂红 + 宣纸白 + 鎏金 + 黛青 + 徽墨）
 */
export class ThemeColors {
  static readonly VERMILION: string = '#B82925';
  static readonly VERMILION_DARK: string = '#8C1B18';
  static readonly VERMILION_LIGHT: string = '#D6453D';
  static readonly VERMILION_SOFT: string = '#FDF0EE';

  static readonly GOLD: string = '#C69749';
  static readonly GOLD_DARK: string = '#9E732D';
  static readonly GOLD_SOFT: string = '#FAF3E4';

  static readonly JADE: string = '#276B59';
  static readonly JADE_DARK: string = '#1A4C3F';
  static readonly JADE_SOFT: string = '#EDF6F3';
  static readonly JADE_BORDER: string = '#BFE0D5';

  static readonly AMBER: string = '#C87A19';
  static readonly AMBER_SOFT: string = '#FDF5E7';

  static readonly SLATE: string = '#5D646B';
  static readonly SLATE_SOFT: string = '#EEF0F2';
  static readonly SLATE_BORDER: string = '#D2D7DC';

  static readonly PAPER_BG: string = '#F8F4EC';
  static readonly PAPER_CARD: string = '#FFFFFF';
  static readonly PAPER_SURFACE: string = '#F3ECE0';
  static readonly PAPER_BORDER: string = '#EAE1D3';
  static readonly EDITOR_PANEL_BG: string = '#FFFDF7';
  static readonly DIALOG_MASK: string = '#8016100E';

  static readonly INK_PRIMARY: string = '#231A17';
  static readonly INK_SECONDARY: string = '#6B5B53';
  static readonly INK_MUTED: string = '#9C8D84';
  static readonly DIVIDER: string = '#EFE7DA';

  static readonly WHITE: string = '#FFFFFF';
  static readonly WHITE_ALPHA_85: string = '#D9FFFFFF';
  static readonly WHITE_ALPHA_65: string = '#A6FFFFFF';
  static readonly WHITE_ALPHA_20: string = '#33FFFFFF';

  static readonly CHART_PALETTE: string[] = [
    '#B82925',
    '#C69749',
    '#276B59',
    '#8A4B38',
    '#4A6B8A',
    '#9E5A7B',
    '#6E7F4B',
    '#7B6B63'
  ];
}

export class ThemeMetrics {
  static readonly PAGE_PADDING: number = 16;
  static readonly CARD_RADIUS: number = 16;
  static readonly SMALL_RADIUS: number = 10;
  static readonly PILL_RADIUS: number = 20;
  static readonly SECTION_GAP: number = 14;
}
