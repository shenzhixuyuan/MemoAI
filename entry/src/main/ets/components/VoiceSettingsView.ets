import {
  VoiceConfig, VoiceService, VOICE_PERSON_FEMALE, VOICE_PERSON_MALE,
  VOICE_INSTALLED, VOICE_DOWNLOADABLE, VOICE_UNAVAILABLE, VOICE_UNKNOWN
} from '../service/VoiceService';
import { uiFont } from '../service/AppearanceService';
import { SpeechService } from '../service/SpeechService';
import { OptionRow, SettingsDivider, SettingsSectionTitle } from './SettingsKit';

/**
 * 播放音色设置：音色（女声/男声）+ 语速 + 试听。
 * 与外观设置页同一套视觉：一张白色圆角卡片、卡内分组标题、行间 0.5vp 浅灰分割线。
 */
@Component
export struct VoiceSettingsView {
  @State config: VoiceConfig = { person: VOICE_PERSON_FEMALE, speed: 1.0 };
  @State previewing: boolean = false;
  /** 男声音色包状态：INSTALLED / GA（可下载）/ EOM（不支持）/ UNKNOWN（查不到） */
  @State maleStatus: string = '';
  @State downloading: boolean = false;
  @State downloadPercent: number = 0;
  @StorageLink(VoiceService.VERSION_KEY) @Watch('reload') voiceVersion: number = 0;

  private speech: SpeechService = new SpeechService();
  /** 试听计时器：TTS 的 onComplete 是「合成完成」而不是「播放完毕」，只能按时长估算 */
  private previewTimer: number = -1;

  aboutToAppear(): void {
    this.reload();
    this.checkMale();
    // 注意：不要用 onState('') 收尾 —— 合成完成回调远早于播放结束，按钮会瞬间弹回「试听」
    this.speech.onNotice = (text: string): void => {
      this.previewing = false;
      this.getUIContext().getPromptAction().showToast({ message: text, duration: 2200 });
    };
  }

  /** 查询男声音色包是否已下载：决定点「男声」时是直接切换还是先下载 */
  private async checkMale(): Promise<void> {
    const status: string = await VoiceService.statusOf(VOICE_PERSON_MALE);
    this.maleStatus = status;
  }

  aboutToDisappear(): void {
    this.clearTimer();
    this.speech.release();
  }

  private clearTimer(): void {
    if (this.previewTimer >= 0) {
      clearTimeout(this.previewTimer);
      this.previewTimer = -1;
    }
  }

  reload(): void {
    VoiceService.get().then((c: VoiceConfig): void => {
      this.config = c;
    });
  }

  private async save(next: VoiceConfig): Promise<void> {
    this.config = next;
    await VoiceService.save(next);
  }

  private setPerson(value: string): void {
    const person: number = Number(value) === VOICE_PERSON_MALE ? VOICE_PERSON_MALE : VOICE_PERSON_FEMALE;
    if (person === VOICE_PERSON_FEMALE) {
      this.stopPreview();
      this.save({ person: person, speed: this.config.speed });
      return;
    }
    this.pickMale();
  }

  /**
   * 选男声：已下载就切换；没下载就先下载音色包（系统级下载，进度显示在卡片里），
   * 下载成功再切换并提示试听。这样就不会出现"选了男声、一播放却提示没下载"的死结。
   */
  private async pickMale(): Promise<void> {
    if (this.downloading) {
      return;
    }
    this.stopPreview();
    if (this.maleStatus === VOICE_INSTALLED) {
      await this.save({ person: VOICE_PERSON_MALE, speed: this.config.speed });
      return;
    }
    if (this.maleStatus === VOICE_UNAVAILABLE) {
      this.toast('当前系统不支持男声，仅可使用女声');
      return;
    }
    if (this.maleStatus === VOICE_UNKNOWN) {
      // 查不到状态（系统旧版本/引擎忙）：不阻塞用户，先切过去，播放时若不可用会有明确提示
      await this.save({ person: VOICE_PERSON_MALE, speed: this.config.speed });
      return;
    }

    this.downloading = true;
    this.downloadPercent = 0;
    const ok: boolean = await VoiceService.ensure(VOICE_PERSON_MALE, (p: number): void => {
      if (p > this.downloadPercent) {
        this.downloadPercent = p;
      }
    });
    this.downloading = false;
    if (ok) {
      this.maleStatus = VOICE_INSTALLED;
      await this.save({ person: VOICE_PERSON_MALE, speed: this.config.speed });
      this.toast('男声已就绪，点「试听」听听看');
    } else {
      this.maleStatus = await VoiceService.statusOf(VOICE_PERSON_MALE);
      this.toast('男声下载失败，请检查网络后重试');
    }
  }

  private toast(text: string): void {
    this.getUIContext().getPromptAction().showToast({ message: text, duration: 2200 });
  }

  private stopPreview(): void {
    if (this.previewing) {
      this.speech.stopSpeak();
      this.clearTimer();
      this.previewing = false;
    }
  }

  /** 卡片下方的动态说明：把"男声要不要下载"直接说清楚 */
  private noteText(): string {
    if (this.downloading) {
      return '正在下载男声音色包，请保持网络连接，完成后会自动切换。';
    }
    if (this.maleStatus === VOICE_UNAVAILABLE) {
      return '当前系统不支持男声音色，只能使用女声。音色与语速只影响点「播放」时的朗读。';
    }
    if (this.maleStatus === VOICE_DOWNLOADABLE) {
      return '男声音色包还没下载：点「男声」会自动下载一次（需联网），之后即可离线使用。';
    }
    return '音色与语速只影响点「播放」时的朗读，不影响文字聊天。';
  }

  /** 语速档位用字符串 id 表示，避免 1.0/1 这种浮点转字符串后比不上的问题 */
  private speedId(): string {
    if (this.config.speed >= 1.1) { return 'fast'; }
    if (this.config.speed <= 0.95) { return 'slow'; }
    return 'normal';
  }

  private setSpeed(value: string): void {
    let speed: number = 1.0;
    if (value === 'slow') { speed = 0.9; }
    if (value === 'fast') { speed = 1.15; }
    this.save({ person: this.config.person, speed: speed });
  }

  /** 试听：用当前音色朗读一句示例，再点一次停止 */
  private async preview(): Promise<void> {
    if (this.downloading) {
      this.toast('音色包还在下载，稍等一下再试听');
      return;
    }
    if (this.previewing) {
      this.speech.stopSpeak();
      this.clearTimer();
      this.previewing = false;
      return;
    }
    const sample: string = '你好，我是你的 AI 助手。以后我会用这个声音，为你朗读回复。';
    this.previewing = true;
    this.clearTimer();
    // 按字数估算播放时长（中文约 5 字/秒），到点自动收起「停止」态
    this.previewTimer = setTimeout((): void => {
      this.previewing = false;
      this.previewTimer = -1;
    }, Math.min(20000, Math.max(2000, sample.length * 220)));
    try {
      await this.speech.speak(sample);
    } catch (e) {
      this.clearTimer();
      this.previewing = false;
      this.getUIContext().getPromptAction().showToast({
        message: '试听失败：' + (e as Error).message, duration: 2200
      });
    }
  }

  build() {
    // 外层 SettingsView 已经提供 Scroll 和统一的页边距，这里不再嵌一层 Scroll
    // （双层滚动会互相抢手势），也不再自带左右/top padding。
    Column() {
      Column() {
        Column() {
          SettingsSectionTitle({ title: '播放音色' })
          OptionRow({
            label: '音色',
            options: [String(VOICE_PERSON_FEMALE), String(VOICE_PERSON_MALE)],
            labels: ['女声', '男声'],
            selected: String(this.config.person),
            onSelect: (v: string): void => { this.setPerson(v); }
          })
          SettingsDivider()

          // 下载进度：点「男声」时若音色包没下载，进度就地显示在音色行下方
          if (this.downloading) {
            Row({ space: 10 }) {
              Stack({ alignContent: Alignment.Start }) {
                Row().width('100%').height(4).borderRadius(2).backgroundColor('#EDEDED')
                Row().width(this.downloadPercent + '%').height(4).borderRadius(2).backgroundColor('#10B981')
              }
              .layoutWeight(1).height(4)
              Text(this.downloadPercent + '%')
                .fontSize(uiFont(11)).fontColor('#8C8C8C').width(36).textAlign(TextAlign.End)
            }
            .width('100%').padding({ left: 16, right: 16, bottom: 12 })
            .alignItems(VerticalAlign.Center)
          }

          OptionRow({
            label: '语速',
            options: ['slow', 'normal', 'fast'],
            labels: ['稍慢', '标准', '稍快'],
            selected: this.speedId(),
            onSelect: (v: string): void => { this.setSpeed(v); }
          })
          SettingsDivider()

          // 试听行：左侧说明，右侧绿色胶囊按钮，和卡片其它行同一套内边距
          Row({ space: 12 }) {
            Column({ space: 3 }) {
              Text('试听').fontSize(uiFont(14)).fontColor('#232323').lineHeight(uiFont(20))
              Text('用当前音色朗读一句示例').fontSize(uiFont(11)).fontColor('#9A9A9A').lineHeight(uiFont(16))
            }
            .layoutWeight(1).alignItems(HorizontalAlign.Start)

            Row({ space: 4 }) {
              Text(this.downloading ? '下载中' : (this.previewing ? '停止' : '试听'))
                .fontSize(uiFont(13)).fontWeight(FontWeight.Medium)
                .fontColor(this.downloading ? '#B3B3B3' : (this.previewing ? '#C0584A' : '#2E5F43'))
            }
            .height(36).constraintSize({ minWidth: 76 }).padding({ left: 14, right: 14 })
            .justifyContent(FlexAlign.Center)
            .backgroundColor(this.downloading ? '#F3F4F4' : (this.previewing ? '#FBEEEC' : '#ECFDF5'))
            .borderRadius(18)
            .onClick((): void => { this.preview(); })
          }
          .width('100%').constraintSize({ minHeight: 54 })
          .padding({ left: 16, right: 16, top: 8, bottom: 10 })
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .padding({ bottom: 4 })
        .backgroundColor('#FFFFFF').borderRadius(16)
        .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

        Text(this.noteText())
          .fontSize(uiFont(12)).fontColor('#8C8C8C').lineHeight(uiFont(18))
          .width('100%').padding({ left: 4, right: 4, top: 12 })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
  }
}
