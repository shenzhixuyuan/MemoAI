import { image } from '@kit.ImageKit';

/**
 * 图片压缩的工作线程（TaskPool）。
 *
 * 为什么必须离开主线程：一张 4000×3000 的输入解码后是 48MB 位图，
 * 解码 + 缩放 + 重编码在 UI 线程会占掉 300~600ms，期间整个列表和输入框都僵住。
 * ArkTS 是单线程模型，只有 TaskPool 能真正并行。
 *
 * 这个文件必须独立、只能 import 系统模块：@Concurrent 函数在子线程里执行，
 * 引用外部变量、闭包或同文件的顶层类都可能拿不到。所有逻辑都写成函数内的局部代码。
 */
@Concurrent
export async function compressJpeg(src: ArrayBuffer, maxEdge: number, quality: number): Promise<ArrayBuffer> {  const source: image.ImageSource = image.createImageSource(src);
  try {
    const info: image.ImageInfo = await source.getImageInfo();
    const w: number = info.size.width;
    const h: number = info.size.height;
    const pixelMap: image.PixelMap = await source.createPixelMap();
    try {
      // EXIF 方向：手机竖拍常见 6（顺时针 90°）。不摆正的话发出去是横躺的，
      // 而重编码会丢掉 EXIF —— 一旦错了就再也纠正不回来。
      let angle: number = 0;
      try {
        const orientation: string = await source.getImageProperty(image.PropertyKey.ORIENTATION);
        const v: string = String(orientation).trim();
        if (v === '3' || v === '4') {
          angle = 180;
        } else if (v === '6' || v === '7') {
          angle = 90;
        } else if (v === '8' || v === '5') {
          angle = 270;
        }
      } catch (e) {
        angle = 0; // 读不到 EXIF 就按原始方向，绝大多数现代照片 orientation=1
      }
      if (angle !== 0) {
        await pixelMap.rotate(angle);
      }

      const longEdge: number = Math.max(w, h);
      if (longEdge > maxEdge && longEdge > 0) {
        const scale: number = maxEdge / longEdge;
        await pixelMap.scale(scale, scale);
      }

      const packer: image.ImagePacker = image.createImagePacker();
      try {
        // 重编码为 JPEG：顺带把 GPS、设备型号这些 EXIF 一并丢掉，只留像素
        return await packer.packing(pixelMap, { format: 'image/jpeg', quality: quality } as image.PackingOption);
      } finally {
        packer.release();
      }
    } finally {
      pixelMap.release();
    }
  } finally {
    source.release();
  }
}

/**
 * 生成聊天列表里用的小缩略图（长边 240）。
 *
 * 为什么不等主图直接缩放：气泡只需要一个 240 的小方块，拿 1568 的主图去渲染，
 * 一张解码后约 9.8MB，一条消息九张图就是近百 MB —— 列表滚动时反复重建节点还会重新解码。
 * 这里用 createPixelMap({desiredSize}) 直接按目标尺寸解码，峰值只有 240×240×4 ≈ 230KB。
 *
 * 入参是**已压好的主图**（EXIF 已丢、方向已摆正），所以这里不用再处理旋转。
 */
@Concurrent
export async function makeThumb(src: ArrayBuffer, maxEdge: number, quality: number): Promise<ArrayBuffer> {
  const source: image.ImageSource = image.createImageSource(src);
  try {
    const info: image.ImageInfo = await source.getImageInfo();
    const w: number = info.size.width;
    const h: number = info.size.height;
    const longEdge: number = Math.max(w, h);
    const scale: number = longEdge > maxEdge && longEdge > 0 ? maxEdge / longEdge : 1;
    const tw: number = Math.max(1, Math.round(w * scale));
    const th: number = Math.max(1, Math.round(h * scale));
    const pixelMap: image.PixelMap = await source.createPixelMap({
      desiredSize: { width: tw, height: th }
    } as image.DecodingOptions);
    try {
      const packer: image.ImagePacker = image.createImagePacker();
      try {
        return await packer.packing(pixelMap, { format: 'image/jpeg', quality: quality } as image.PackingOption);
      } finally {
        packer.release();
      }
    } finally {
      pixelMap.release();
    }
  } finally {
    source.release();
  }
}
