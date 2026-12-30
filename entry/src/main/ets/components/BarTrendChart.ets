import { ThemeColors } from '../constants/ThemeConstants';
import { MonthlyStat } from '../model/StatisticsModel';

/**
 * 原生 ArkUI Canvas 月度收支双柱对比图（朱砂红=收礼，黛青=随礼）
 */
@Component
export struct BarTrendChart {
  @Prop @Watch('onDataChange') months: MonthlyStat[] = [];

  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private canvasReady: boolean = false;

  onDataChange(): void {
    if (this.canvasReady) {
      this.drawBars();
    }
  }

  private drawBars(): void {
    const width: number = this.ctx.width;
    const height: number = this.ctx.height;
    if (width <= 0 || height <= 0) {
      return;
    }
    this.ctx.clearRect(0, 0, width, height);

    const padTop: number = 14;
    const padBottom: number = 24;
    const padLeft: number = 8;
    const padRight: number = 8;
    const chartW: number = width - padLeft - padRight;
    const chartH: number = height - padTop - padBottom;
    if (chartW <= 0 || chartH <= 0) {
      return;
    }

    // 绘制宣纸水平参考线
    this.ctx.strokeStyle = ThemeColors.DIVIDER;
    this.ctx.lineWidth = 1;
    for (let g: number = 0; g <= 3; g++) {
      const y: number = padTop + (chartH * g) / 3;
      this.ctx.beginPath();
      this.ctx.moveTo(padLeft, y);
      this.ctx.lineTo(width - padRight, y);
      this.ctx.stroke();
    }

    const monthList: MonthlyStat[] = this.months;
    let maxVal: number = 0;
    for (let i: number = 0; i < monthList.length; i++) {
      if (monthList[i].received > maxVal) {
        maxVal = monthList[i].received;
      }
      if (monthList[i].given > maxVal) {
        maxVal = monthList[i].given;
      }
    }
    if (maxVal <= 0) {
      maxVal = 1000;
    }

    const count: number = monthList.length > 0 ? monthList.length : 12;
    const groupW: number = chartW / count;
    const barW: number = Math.max(4, Math.min(14, (groupW - 6) / 2));

    for (let i: number = 0; i < monthList.length; i++) {
      const m: MonthlyStat = monthList[i];
      const groupCenter: number = padLeft + groupW * i + groupW / 2;

      const recH: number = m.received > 0 ? Math.max(4, (m.received / maxVal) * chartH) : 0;
      const givH: number = m.given > 0 ? Math.max(4, (m.given / maxVal) * chartH) : 0;

      if (recH > 0) {
        this.ctx.fillStyle = ThemeColors.VERMILION;
        this.ctx.fillRect(groupCenter - barW - 1, padTop + chartH - recH, barW, recH);
      }

      if (givH > 0) {
        this.ctx.fillStyle = ThemeColors.JADE;
        this.ctx.fillRect(groupCenter + 1, padTop + chartH - givH, barW, givH);
      }

      // 月份标签（显示 1, 3, 5, 7, 9, 12 月，避免 360vp 屏相邻月份标签重叠）
      if (i === 0 || i === 2 || i === 4 || i === 6 || i === 8 || i === 11) {
        this.ctx.fillStyle = ThemeColors.INK_MUTED;
        this.ctx.font = '10vp sans-serif';
        this.ctx.textAlign = 'center';
        this.ctx.fillText(`${m.month}月`, groupCenter, height - 6);
      }
    }
  }

  build() {
    Column({ space: 8 }) {
      Row({ space: 16 }) {
        Row({ space: 6 }) {
          Row()
            .width(10)
            .height(10)
            .borderRadius(3)
            .backgroundColor(ThemeColors.VERMILION)
          Text('收礼')
            .fontSize(12)
            .fontColor(ThemeColors.INK_SECONDARY)
        }

        Row({ space: 6 }) {
          Row()
            .width(10)
            .height(10)
            .borderRadius(3)
            .backgroundColor(ThemeColors.JADE)
          Text('随礼')
            .fontSize(12)
            .fontColor(ThemeColors.INK_SECONDARY)
        }
      }
      .width('100%')
      .justifyContent(FlexAlign.End)

      Canvas(this.ctx)
        .width('100%')
        .height(170)
        .accessibilityText('月度收礼与随礼收支趋势柱状图')
        .onReady(() => {
          this.canvasReady = true;
          this.drawBars();
        })
        .onAreaChange((_oldVal: Area, _newVal: Area) => {
          if (this.canvasReady) {
            this.drawBars();
          }
        })
    }
    .width('100%')
  }
}
