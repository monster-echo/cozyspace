/** 系统符号图标。字号即占位（≥ 24vp），满足评审的 12vp 推荐线。 */
@ComponentV2
export struct IconGlyph {
  @Param name: Resource = $r('sys.symbol.timer');
  @Param glyphSize: number = 24;
  @Param color: ResourceColor = '#F5F2FB';

  build() {
    SymbolGlyph(this.name)
      .fontSize(this.glyphSize)
      .fontColor([this.color])
      .accessibilityLevel('no')
  }
}

/** 毛玻璃圆钮：场景页上的统计、设置这类只有一个图标的入口。 */
@ComponentV2
export struct GlassIconButton {
  @Param icon: Resource = $r('sys.symbol.gearshape');
  @Param a11y: string = '';
  @Param buttonSize: number = 44;
  @Param iconSize: number = 22;
  @Event onTap: () => void = () => {};

  build() {
    Button({ type: ButtonType.Circle }) {
      IconGlyph({ name: this.icon, glyphSize: this.iconSize, color: '#F5F2FB' })
    }
    .width(this.buttonSize)
    .height(this.buttonSize)
    .backgroundColor('rgba(18,20,28,0.72)')
    .border({ width: 1, color: 'rgba(255,255,255,0.16)' })
    .backdropBlur(16)
    .accessibilityText(this.a11y)
    .onClick((): void => this.onTap())
  }
}

/** 返回键：固定用 16×16vp 的 SVG 资源——系统 chevron 字形只占字号的一半，评审不达标。 */
@ComponentV2
export struct BackButton {
  @Param dark: boolean = false;
  @Event onTap: () => void = () => {};

  build() {
    Button({ type: ButtonType.Circle }) {
      Image($r('app.media.ic_shell_back'))
        .width(16)
        .height(16)
        .fillColor(this.dark ? '#F5F2FB' : $r('app.color.ink_primary'))
    }
    .width(44)
    .height(44)
    .backgroundColor(this.dark ? 'rgba(18,20,28,0.72)' : $r('app.color.bg_card'))
    .borderRadius(22)
    .accessibilityText('返回')
    .onClick((): void => this.onTap())
  }
}

/** 金色 PRO 小角标，复用 core-shell 的配色。 */
@ComponentV2
export struct ProTag {
  @Param label: string = 'PRO';

  build() {
    Text(this.label)
      .fontSize(12)
      .fontWeight(FontWeight.Bold)
      .fontColor(Color.White)
      .padding({ left: 6, right: 6, top: 1, bottom: 1 })
      .borderRadius(6)
      .backgroundColor($r('app.color.pro_gold'))
      .accessibilityLevel('no')
  }
}

/** 分段选择：两三个互斥的选项。 */
@ComponentV2
export struct SegmentBar {
  @Param options: string[] = [];
  @Param index: number = 0;
  @Param dark: boolean = false;
  @Event onSelect: (index: number) => void = () => {};

  build() {
    Row({ space: 4 }) {
      ForEach(this.options, (option: string, i: number) => {
        Text(option)
          .fontSize(14)
          .fontWeight(i === this.index ? FontWeight.Medium : FontWeight.Regular)
          .fontColor(i === this.index
            ? (this.dark ? '#1C1626' : Color.White)
            : (this.dark ? '#C9C3D8' : $r('app.color.ink_secondary')))
          .padding({ left: 14, right: 14, top: 8, bottom: 8 })
          .borderRadius(18)
          .backgroundColor(i === this.index
            ? (this.dark ? '#8B7FD6' : $r('app.color.accent_strong'))
            : (this.dark ? 'rgba(255,255,255,0.10)' : $r('app.color.bg_card')))
          .onClick((): void => this.onSelect(i))
      }, (option: string) => option)
    }
    .padding(4)
    .borderRadius(22)
    .backgroundColor(this.dark ? 'rgba(18,20,28,0.55)' : $r('app.color.accent_soft'))
  }
}

/** 水平条形的用量图：专注分布、星光余额都用它。 */
@ComponentV2
export struct BarRow {
  @Param label: string = '';
  @Param value: string = '';
  /** 0~1 */
  @Param ratio: number = 0;

  build() {
    Row({ space: 12 }) {
      Text(this.label)
        .fontSize(14)
        .fontColor($r('app.color.ink_primary'))
        .constraintSize({ minWidth: 48, maxWidth: 110 })
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Stack({ alignContent: Alignment.Start }) {
        Row()
          .width('100%')
          .height(10)
          .borderRadius(5)
          .backgroundColor($r('app.color.line'))
          .border({ width: 1, color: $r('app.color.field_border') })
        Row()
          .height(10)
          .borderRadius(5)
          .width(`${Math.max(3, Math.round(Math.max(0, Math.min(1, this.ratio)) * 100))}%`)
          .backgroundColor($r('app.color.bar_fill'))
      }
      .layoutWeight(1)
      .height(10)
      .accessibilityLevel('no')
      Text(this.value)
        .fontSize(13)
        .fontColor($r('app.color.ink_secondary'))
        .fontFeature('tnum')
    }
    .width('100%')
    .constraintSize({ minHeight: 32 })
  }
}
