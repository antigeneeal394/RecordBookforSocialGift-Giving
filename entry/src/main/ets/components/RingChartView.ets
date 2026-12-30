import { ThemeColors } from '../constants/ThemeConstants';
import { CategoryStat } from '../model/StatisticsModel';
import { APP_STORAGE_AMOUNT_MASKED } from '../service/AppStateService';
import { FormatUtil } from '../utils/FormatUtil';

/**
 * 原生 ArkUI Canvas 事由占比圆环图（零三方依赖）
 */
@Component
export struct RingChartView {
  @StorageProp(APP_STORAGE_AMOUNT_MASKED) amountMasked: boolean = false;
  @Prop @Watch('onDataChange') items: CategoryStat[] = [];
  @Prop @Watch('onDataChange') centerTitle: string = '总计';
  @Prop @Watch('onDataChange') centerTotal: number = 0;

  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private canvasReady: boolean = false;

  onDataChange(): void {
    if (this.canvasReady) {
      this.drawRing();
    }
  }

  private drawRing(): void {
    const width: number = this.ctx.width;
    const height: number = this.ctx.height;
    if (width <= 0 || height <= 0) {
      return;
    }
    this.ctx.clearRect(0, 0, width, height);

    const cx: number = width / 2;
    const cy: number = height / 2;
    const radius: number = Math.min(cx, cy) - 18;
    if (radius <= 0) {
      return;
    }
    const lineWidth: number = 22;

    const segItems: CategoryStat[] = this.items;
    if (segItems.length === 0 || this.centerTotal <= 0) {
      this.ctx.beginPath();
      this.ctx.arc(cx, cy, radius, 0, Math.PI * 2);
      this.ctx.lineWidth = lineWidth;
      this.ctx.strokeStyle = ThemeColors.PAPER_SURFACE;
      this.ctx.stroke();
      return;
    }

    let startAngle: number = -Math.PI / 2;
    const gap: number = segItems.length > 1 ? 0.035 : 0;

    for (let i: number = 0; i < segItems.length; i++) {
      const seg: CategoryStat = segItems[i];
      if (!Number.isFinite(seg.ratio) || seg.ratio <= 0) {
        continue;
      }
      const sweep: number = seg.ratio * Math.PI * 2;
      if (sweep <= 0.005) {
        continue;
      }
      const endAngle: number = startAngle + (sweep <= gap ? Math.max(0.008, sweep) : sweep - gap);
      this.ctx.beginPath();
      this.ctx.arc(cx, cy, radius, startAngle, endAngle);
      this.ctx.lineWidth = lineWidth;
      this.ctx.lineCap = 'butt';
      this.ctx.strokeStyle = seg.color;
      this.ctx.stroke();
      startAngle += sweep;
    }

    // 细金内圈装饰线
    const innerRadius: number = radius - lineWidth / 2 - 5;
    if (innerRadius > 0) {
      this.ctx.beginPath();
      this.ctx.arc(cx, cy, innerRadius, 0, Math.PI * 2);
      this.ctx.lineWidth = 1;
      this.ctx.strokeStyle = '#E5D3B3';
      this.ctx.stroke();
    }
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Canvas(this.ctx)
        .width(184)
        .height(184)
        .accessibilityText(`${this.centerTitle}分类占比圆环图，总计${FormatUtil.formatAmount(this.centerTotal, this.amountMasked)}`)
        .onReady(() => {
          this.canvasReady = true;
          this.drawRing();
        })
        .onAreaChange((_oldVal: Area, _newVal: Area) => {
          if (this.canvasReady) {
            this.drawRing();
          }
        })

      Column({ space: 4 }) {
        Text(this.centerTitle)
          .fontSize(12)
          .fontColor(ThemeColors.INK_MUTED)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(FormatUtil.formatAmount(this.centerTotal, this.amountMasked))
          .fontSize(16)
          .minFontSize(11)
          .maxFontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeColors.INK_PRIMARY)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .constraintSize({ maxWidth: 112 })
      .alignItems(HorizontalAlign.Center)
    }
    .width(184)
    .height(184)
  }
}
