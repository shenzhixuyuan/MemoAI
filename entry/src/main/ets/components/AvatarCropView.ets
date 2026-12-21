import { image } from '@kit.ImageKit';
import { AvatarService } from '../service/AvatarService';
import { HapticService } from '../service/HapticService';

/**
 * 头像「移动和缩放」页（参照 QQ）：圆形裁剪框；图片可拖动、双指缩放；
 * 点「完成」后按预览参数裁剪为 256×256 头像。
 *
 * 2026-11-28 重构：图片和遮罩统一由 Canvas 绘制。
 * 之前用 Image 组件 + width/scale 实现，实测两个问题：
 * 1) Image 的宽高会被父级 280 约束裁掉，图片填不满圆形；
 * 2) .scale() 在父级 clip 下会连裁剪窗口一起缩放，放大反而让可见区域变小（实测 322vp 只画出 241vp）。
 * Canvas 里直接用 drawImage 指定目标矩形，坐标就是 vp，缩放/位移/裁剪全部可预期。
 */
@Component
export struct AvatarCropView {
  @Prop src: string = '';
  @Prop kind: 'mine' | 'ai' = 'mine';
  onDone: (path: string) => void = (): void => {};
  onCancel: () => void = (): void => {};

  private readonly previewSize: number = 280; // vp，圆形裁剪框直径
  private readonly overscan: number = 1.15;   // cover 之外再放大 15%，留出左右/上下拖拽余量
  @State zoom: number = 1;
  @State offsetX: number = 0;
  @State offsetY: number = 0;
  @State baseW: number = 0; // cover 填满裁剪方框后的宽（vp）
  @State baseH: number = 0;
  @State busy: boolean = false;

  private photo: image.PixelMap | undefined = undefined;
  private startScale: number = 1;
  private startX: number = 0;
  private startY: number = 0;

  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private canvasContext: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);

  aboutToAppear(): void {
    if (this.src.length === 0) {
      return;
    }
    this.loadPhoto();
  }

  private async loadPhoto(): Promise<void> {
    try {
      const source: image.ImageSource = image.createImageSource(this.src);
      const info: image.ImageInfo = await source.getImageInfo();
      const cover: number = Math.max(this.previewSize / info.size.width,
        this.previewSize / info.size.height) * this.overscan;
      this.baseW = Math.round(info.size.width * cover);
      this.baseH = Math.round(info.size.height * cover);
      this.photo = await source.createPixelMap();
      this.draw();
    } catch (e) {
      this.toast('图片读取失败');
    }
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 1400 });
  }

  private clampOffsets(): void {
    const maxX: number = Math.max(0, (this.baseW * this.zoom - this.previewSize) / 2);
    const maxY: number = Math.max(0, (this.baseH * this.zoom - this.previewSize) / 2);
    this.offsetX = Math.max(-maxX, Math.min(maxX, this.offsetX));
    this.offsetY = Math.max(-maxY, Math.min(maxY, this.offsetY));
  }

  /** 画布单位是 vp：先画圆内图片，再用 evenodd 把圆外压暗，最后描一圈白边 */
  private draw(): void {
    const ctx: CanvasRenderingContext2D = this.canvasContext;
    const w: number = ctx.width;
    const h: number = ctx.height;
    if (w <= 0 || h <= 0) {
      return;
    }
    const cx: number = w / 2;
    const cy: number = h / 2;
    const radius: number = this.previewSize / 2;

    ctx.clearRect(0, 0, w, h);

    // 圆内图片
    if (this.photo !== undefined && this.baseW > 0) {
      const dw: number = this.baseW * this.zoom;
      const dh: number = this.baseH * this.zoom;
      ctx.save();
      ctx.beginPath();
      ctx.arc(cx, cy, radius, 0, Math.PI * 2);
      ctx.clip();
      ctx.drawImage(this.photo, cx - dw / 2 + this.offsetX, cy - dh / 2 + this.offsetY, dw, dh);
      ctx.restore();
    }

    // 圆外压暗：整块矩形 + 反向圆，evenodd 挖孔（不会擦掉圆内已经画好的图片）
    ctx.beginPath();
    ctx.rect(0, 0, w, h);
    ctx.arc(cx, cy, radius, 0, Math.PI * 2, true);
    ctx.fillStyle = 'rgba(0, 0, 0, 0.55)';
    ctx.fill('evenodd');

    // 白色圆环
    ctx.beginPath();
    ctx.arc(cx, cy, radius, 0, Math.PI * 2);
    ctx.strokeStyle = '#FFFFFF';
    ctx.lineWidth = 1.5;
    ctx.stroke();
  }

  private async finish(): Promise<void> {
    if (this.busy) {
      return;
    }
    this.busy = true;
    try {
      const path: string = await AvatarService.cropAndSave(this.kind, this.src,
        this.zoom, this.offsetX, this.offsetY, this.previewSize, this.overscan);
      this.onDone(path);
    } catch (e) {
      this.toast('保存失败：' + (e as Error).message);
    } finally {
      this.busy = false;
    }
  }

  build() {
    Column() {
      // 顶部标题栏：左返回 / 居中标题 / 右完成
      Row() {
        Row() {
          Text('‹').fontSize(28).fontColor('#FFFFFF')
        }
        .width(44).height(44).justifyContent(FlexAlign.Center)
        .onClick((): void => { HapticService.tap(); this.onCancel(); })

        Blank()
        Text('移动和缩放').fontSize(17).fontWeight(FontWeight.Medium).fontColor('#FFFFFF')
        Blank()

        Row() {
          Text(this.busy ? '保存中' : '完成')
            .fontSize(14).fontColor('#FFFFFF')
        }
        .width(64).height(36).borderRadius(18)
        .backgroundColor('#10B981').justifyContent(FlexAlign.Center)
        .onClick((): void => { HapticService.confirm(); this.finish(); })
      }
      .width('100%').height(56).padding({ left: 12, right: 12 })
      .backgroundColor('#000000')

      // 预览区：图片 + 圆形遮罩 + 圆环全部由一个 Canvas 画出来
      Canvas(this.canvasContext)
        .width('100%').layoutWeight(1)
        .backgroundColor('#000000')
        .onReady((): void => { this.draw(); })
        .onAreaChange((oldArea: Area, newArea: Area): void => { this.draw(); })
        .gesture(GestureGroup(GestureMode.Parallel,
          PanGesture({ distance: 1 })
            .onActionStart((): void => {
              this.startX = this.offsetX;
              this.startY = this.offsetY;
            })
            .onActionUpdate((event: PanGestureEvent): void => {
              this.offsetX = this.startX + event.offsetX;
              this.offsetY = this.startY + event.offsetY;
              this.clampOffsets();
              this.draw();
            }),
          PinchGesture()
            .onActionStart((): void => { this.startScale = this.zoom; })
            .onActionUpdate((event: PinchGestureEvent): void => {
              this.zoom = Math.max(1, Math.min(4, this.startScale * event.scale));
              this.clampOffsets();
              this.draw();
            })
        ))

      Row() {
        Text('base ' + this.baseW + 'x' + this.baseH + ' canvas ' + Math.round(this.canvasContext.width) + 'x' + Math.round(this.canvasContext.height) + ' zoom ' + this.zoom.toFixed(2)).fontSize(12).fontColor('#B3B3B3')
      }
      .width('100%').height(52).justifyContent(FlexAlign.Center)
      .backgroundColor('#000000')
    }
    .width('100%').height('100%')
    .backgroundColor('#000000')
  }
}
