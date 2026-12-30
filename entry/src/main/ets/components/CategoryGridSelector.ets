import { AppConstants, CategoryOption } from '../constants/AppConstants';
import { ThemeColors } from '../constants/ThemeConstants';

/**
 * 自适应手机屏幕宽度的 4 列等宽印章事由网格组件
 * 通过 Row + layoutWeight(1) + 尾行等权占位槽实现 360vp~430vp+ 全屏均匀铺满，无右侧留白
 */
@Component
export struct CategoryGridSelector {
  @Prop selectedCategory: string = '婚礼';
  onSelect: (categoryLabel: string) => void = (): void => {};

  private readonly columnCount: number = 4;
  private readonly categoryRows: CategoryOption[][] = AppConstants.chunkCategories(4);

  build() {
    Column({ space: 8 }) {
      ForEach(this.categoryRows, (row: CategoryOption[], rowIdx: number) => {
        Row({ space: 6 }) {
          ForEach(row, (cat: CategoryOption) => {
            Row({ space: 3 }) {
              Text(cat.sealChar)
                .width(18)
                .height(18)
                .flexShrink(0)
                .textAlign(TextAlign.Center)
                .fontSize(10)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.selectedCategory === cat.label ? ThemeColors.WHITE : cat.color)
                .backgroundColor(this.selectedCategory === cat.label ? cat.color : ThemeColors.PAPER_BG)
                .border({ width: 1, color: cat.color })
                .borderRadius(4)

              Text(cat.label)
                .fontSize(12)
                .minFontSize(10)
                .maxFontSize(12)
                .fontWeight(this.selectedCategory === cat.label ? FontWeight.Bold : FontWeight.Normal)
                .fontColor(this.selectedCategory === cat.label ? cat.color : ThemeColors.INK_PRIMARY)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .flexShrink(1)
            }
            .layoutWeight(1)
            .constraintSize({ minHeight: 38 })
            .padding({ left: 2, right: 2, top: 4, bottom: 4 })
            .justifyContent(FlexAlign.Center)
            .alignItems(VerticalAlign.Center)
            .backgroundColor(this.selectedCategory === cat.label ? cat.softBg : ThemeColors.PAPER_BG)
            .border({
              width: 1,
              color: this.selectedCategory === cat.label ? cat.color : ThemeColors.PAPER_BORDER
            })
            .borderRadius(10)
            .onClick(() => {
              this.onSelect(cat.label);
            })
          }, (cat: CategoryOption): string =>
            `cgs_${cat.id}_${this.selectedCategory === cat.label ? 1 : 0}`
          )

          ForEach(AppConstants.buildSpacerIndices(row.length, this.columnCount), (spIdx: number) => {
            Column()
              .layoutWeight(1)
              .constraintSize({ minHeight: 38 })
          }, (spIdx: number): string => `cgs_sp_${rowIdx}_${spIdx}`)
        }
        .width('100%')
      }, (_row: CategoryOption[], rowIdx: number): string => `cgs_row_${rowIdx}_${this.selectedCategory}`)
    }
    .width('100%')
  }
}
