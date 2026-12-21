/**
 * 极简图标：24x24 的手绘 SVG 资源图（app.media.ic_*），运行时按 iconSize 缩放 + 单色着色。
 *  - 线条版：`name`（ic_chat / ic_note / …），用于未选中态、正文入口
 *  - 实心版：`filled: true`（ic_chat_fill / ic_note_fill / …），用于选中态、设置页图标砖
 *
 * 为什么不用 Path 手绘（真机踩过的坑，别再改回去）：
 *  - Shape + viewPort 缩放：这台机器上 viewPort 缩放对几何坐标基本不生效，
 *    描边却按 vp 正常缩放，结果图标只有 ~9vp 且糊在盒子左上角（28vp→32vp 反而更小）。
 *  - 自己去乘 iconSize/24 换算坐标：描边对了、几何仍被压到 0.42 倍，同样贴左上角。
 *  - Path 的 fill(Color.Transparent) 还会失效，图标被填成实心块。
 *  → 结论：形状交给 SVG（Image 按 width/height 等比缩放，行为稳定），
 *    颜色交给 colorFilter 矩阵，任何单色 SVG 都能染成任意颜色。
 *
 * 其它约束：
 *  - 调用方不要再写 .width()/.height() 覆盖，统一用 iconSize 属性。
 *  - iconSize 不能命名为 size —— 与 CustomComponent 基类的 size() 冲突（10505001）。
 */
@Component
export struct LineIcon {
  @Prop name: string = 'chat';
  @Prop color: string = '#8C8C8C';
  @Prop iconSize: number = 26;
  @Prop filled: boolean = false;

  private hasFilled(): boolean {
    return this.name === 'chat' || this.name === 'note' || this.name === 'person' ||
      this.name === 'cloud' || this.name === 'database' || this.name === 'trash' ||
      this.name === 'stop';
  }

  private source(): Resource {
    const solid: boolean = this.filled && this.hasFilled();
    if (this.name === 'note') {
      return solid ? $r('app.media.ic_note_fill') : $r('app.media.ic_note');
    }
    if (this.name === 'person') {
      return solid ? $r('app.media.ic_person_fill') : $r('app.media.ic_person');
    }
    if (this.name === 'link') {
      return $r('app.media.ic_link');
    }
    if (this.name === 'cloud') {
      return solid ? $r('app.media.ic_cloud_fill') : $r('app.media.ic_cloud');
    }
    if (this.name === 'database') {
      return solid ? $r('app.media.ic_database_fill') : $r('app.media.ic_database');
    }
    if (this.name === 'trash') {
      return solid ? $r('app.media.ic_trash_fill') : $r('app.media.ic_trash');
    }
    if (this.name === 'mic') {
      return $r('app.media.ic_mic');
    }
    if (this.name === 'speaker') {
      return $r('app.media.ic_speaker');
    }
    if (this.name === 'copy') {
      return $r('app.media.ic_copy');
    }
    if (this.name === 'format') {
      return $r('app.media.ic_format');
    }
    if (this.name === 'quote') {
      return $r('app.media.ic_quote');
    }
    if (this.name === 'close') {
      return $r('app.media.ic_close');
    }
    if (this.name === 'drag') {
      return $r('app.media.ic_drag');
    }
    if (this.name === 'search') {
      return $r('app.media.ic_search');
    }
    if (this.name === 'tune') {
      return $r('app.media.ic_tune');
    }
    if (this.name === 'palette') {
      return $r('app.media.ic_palette');
    }
    if (this.name === 'folder') {
      return $r('app.media.ic_folder');
    }
    if (this.name === 'list') {
      return $r('app.media.ic_list');
    }
    if (this.name === 'star') {
      return $r('app.media.ic_star');
    }
    if (this.name === 'robot') {
      return $r('app.media.ic_robot');
    }
    if (this.name === 'code') {
      return $r('app.media.ic_code');
    }
    if (this.name === 'send') {
      return $r('app.media.ic_send');
    }
    if (this.name === 'plus') {
      return $r('app.media.ic_plus');
    }
    if (this.name === 'image') {
      return $r('app.media.ic_image');
    }
    if (this.name === 'camera') {
      return $r('app.media.ic_camera');
    }
    if (this.name === 'file') {
      return $r('app.media.ic_file');
    }
    if (this.name === 'stop') {
      return $r('app.media.ic_stop_fill');
    }
    if (this.name === 'check') {
      return $r('app.media.ic_check');
    }
    if (this.name === 'bookmark') {
      return $r('app.media.ic_bookmark');
    }
    if (this.name === 'refresh') {
      return $r('app.media.ic_refresh');
    }
    return solid ? $r('app.media.ic_chat_fill') : $r('app.media.ic_chat');
  }

  /** 把 #RRGGBB 染成目标色的 4x5 颜色矩阵（保留 alpha，纯色替换 RGB） */
  private tintMatrix(): number[] {
    let hex: string = this.color.replace('#', '');
    if (hex.length === 8) {
      hex = hex.substring(2); // #AARRGGBB → 取后 6 位
    }
    let r: number = 0.6;
    let g: number = 0.6;
    let b: number = 0.6;
    if (hex.length === 6) {
      r = parseInt(hex.substring(0, 2), 16) / 255;
      g = parseInt(hex.substring(2, 4), 16) / 255;
      b = parseInt(hex.substring(4, 6), 16) / 255;
    }
    // 注意：colorFilter 的偏移列是 0~1 归一化值，不是 0~255。
    // 写成 r*255 会被钳到 1.0，整张图变纯白（当时三个图标在白色底栏上直接"消失"）。
    return [
      0, 0, 0, 0, r,
      0, 0, 0, 0, g,
      0, 0, 0, 0, b,
      0, 0, 0, 1, 0
    ];
  }

  build() {
    Image(this.source())
      .width(this.iconSize)
      .height(this.iconSize)
      .objectFit(ImageFit.Contain)
      .colorFilter(this.tintMatrix())
      .draggable(false)
      .interpolation(ImageInterpolation.High)
  }
}
