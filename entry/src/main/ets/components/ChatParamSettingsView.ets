import {
  ChatParamService, THINKING_LEVELS, ThinkingLevel, levelIndexOf,
  temperatureHint, roundTemp, effortFor, TEMP_MIN, TEMP_MAX, EXTRACT_TEMPERATURE
} from '../service/ChatParamService';
import { uiFont } from '../service/AppearanceService';
import { ModelCapability } from '../service/ModelCapability';

/**
 * 一档「思考强度」。必须是独立 @Component：
 * @Builder 按值传参时父组件状态变化不会重绘，点档位会出现「数据变了但勾选没动」。
 */
@Component
struct LevelRow {
  @Prop name: string = '';
  @Prop badge: string = '';
  @Prop summary: string = '';
  @Prop selected: boolean = false;
  onTap: () => void = (): void => {};

  build() {
    Row({ space: 10 }) {
      Column({ space: 2 }) {
        Row({ space: 8 }) {
          Text(this.name).fontSize(uiFont(14))
            .fontWeight(this.selected ? FontWeight.Medium : FontWeight.Normal)
            .fontColor(this.selected ? '#2E5F43' : '#232323')
          Text(this.badge)
            .fontSize(uiFont(11)).fontColor(this.selected ? '#059669' : '#B3B3B3')
            .padding({ left: 6, right: 6, top: 1, bottom: 1 })
            .backgroundColor(this.selected ? '#ECFDF5' : '#F5F7F6')
            .borderRadius(6)
        }
        .alignItems(VerticalAlign.Center)

        Text(this.summary).fontSize(uiFont(11)).fontColor('#8C8C8C').lineHeight(uiFont(16))
      }
      .layoutWeight(1).alignItems(HorizontalAlign.Start)

      // 勾选态用实心圆点，未选留空心圈：比文字「已选」更快扫读
      Stack() {
        if (this.selected) {
          Column().width(10).height(10).borderRadius(5).backgroundColor('#10B981')
        }
      }
      .width(20).height(20).borderRadius(10)
      .border({ width: 1.5, color: this.selected ? '#10B981' : '#D6DBD8' })
    }
    .width('100%')
    .constraintSize({ minHeight: 44 })
    .padding({ left: 16, right: 16, top: 8, bottom: 8 })
    .alignItems(VerticalAlign.Center)
    .onClick((): void => { this.onTap(); })
  }
}

/**
 * 对话参数：思考强度（低/中/高/Max + 对应温度）+ 温度滑杆 + 人话解释。
 * 只影响对话；记忆抽取固定 0.1，页脚写明。
 */
@Component
export struct ChatParamSettingsView {
  @State temperature: number = 0.7;
  /** 当前模型名 + 它到底吃不吃 temperature：换成推理模型要让用户看见「这档不生效」 */
  @State modelName: string = '';
  @State tempSupported: boolean = true;
  @StorageLink(ChatParamService.VERSION_KEY) @Watch('reload') version: number = 0;

  aboutToAppear(): void {
    this.reload();
  }

  async reload(): Promise<void> {
    this.temperature = await ChatParamService.temperature();
    this.modelName = await ChatParamService.activeModel();
    this.tempSupported = ModelCapability.supportsTemperature(this.modelName);
  }

  private async pickLevel(index: number): Promise<void> {
    await ChatParamService.setLevel(index);
    await this.reload();
  }

  private async moveTemperature(value: number): Promise<void> {
    const next: number = roundTemp(value);
    if (next === this.temperature) {
      return; // 拖动时同一档位会重复回调，不重复写库
    }
    this.temperature = next;
    await ChatParamService.setTemperature(next);
  }

  private levelName(): string {
    const i: number = levelIndexOf(this.temperature);
    return i >= 0 ? THINKING_LEVELS[i].name : '自定义';
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Column({ space: 12 }) {
        // ---------- 思考强度 ----------
        Column({ space: 0 }) {
          Row({ space: 6 }) {
            Text('思考强度').fontSize(uiFont(13)).fontWeight(FontWeight.Medium).fontColor('#232323')
            Text(this.tempSupported ? '温度档位' : '推理档位')
              .fontSize(uiFont(11)).fontColor('#8C8C8C')
              .padding({ left: 6, right: 6, top: 1, bottom: 1 })
              .backgroundColor('#F2F4F3').borderRadius(6)
            Blank()
            Text('当前：' + this.levelName()).fontSize(uiFont(11)).fontColor('#8C8C8C')
          }
          .width('100%').padding({ left: 16, right: 16, top: 12, bottom: 2 })
          .alignItems(VerticalAlign.Center)

          Text(this.tempSupported
            ? '这四档就是四个常用温度值，不是推理模型的 reasoning effort。越高越发散、越敢联想；' +
              '越低越稳、越贴事实。选档位 = 把下面的温度设为它的值。'
            : '这四档是推理强度（reasoning_effort），不是温度。越高想得越久、越敢联想；' +
              '越低越快、越贴事实。选档位 = 设定下方那个参数。')
            .fontSize(uiFont(11)).fontColor('#8C8C8C').lineHeight(uiFont(17))
            .width('100%').padding({ left: 16, right: 16, bottom: 6 })

          ForEach(THINKING_LEVELS, (level: ThinkingLevel, index: number) => {
            Column() {
              LevelRow({
                name: level.name,
                badge: this.tempSupported ? '温度 ' + level.temperature.toFixed(1) : '推理 ' + effortFor(level.temperature),
                summary: level.summary,
                selected: levelIndexOf(this.temperature) === index,
                onTap: (): void => { this.pickLevel(index); }
              })
              if (index < THINKING_LEVELS.length - 1) {
                Divider().color('#F2F4F3').strokeWidth(0.5).margin({ left: 16, right: 16 })
              }
            }
            .width('100%')
          }, (level: ThinkingLevel, index: number) =>
            level.name + '_' + String(levelIndexOf(this.temperature) === index))
        }
        .width('100%').padding({ bottom: 6 })
        .backgroundColor('#FFFFFF').borderRadius(16)
        .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

        // ---------- 温度 / 推理强度 ----------
        // 思考型模型不读 temperature：这时把滑杆整块换掉，不留一个拖了没反应的死控件
        Column({ space: 10 }) {
          Row({ space: 8 }) {
            Text(this.tempSupported ? '温度 temperature' : '推理强度 reasoning_effort')
              .fontSize(uiFont(13)).fontWeight(FontWeight.Medium).fontColor('#232323')
            Blank()
            Text(this.tempSupported ? this.temperature.toFixed(1) : effortFor(this.temperature))
              .fontSize(uiFont(15)).fontWeight(FontWeight.Medium).fontColor('#059669')
          }
          .width('100%').alignItems(VerticalAlign.Center)

          if (this.tempSupported) {
            Slider({
              value: this.temperature,
              min: TEMP_MIN,
              max: TEMP_MAX,
              step: 0.1,
              style: SliderStyle.OutSet
            })
              .width('100%')
              .blockColor('#FFFFFF')
              .trackColor('#E8ECE9')
              .selectedColor('#10B981')
              .onChange((value: number): void => { this.moveTemperature(value); })

            Row() {
              Text('0 · 固定').fontSize(uiFont(10)).fontColor('#B3B3B3')
              Blank()
              Text('1 · 灵活').fontSize(uiFont(10)).fontColor('#B3B3B3')
              Blank()
              Text('2 · 发散').fontSize(uiFont(10)).fontColor('#B3B3B3')
            }
            .width('100%')

            // 实时人话解释：不用用户自己去猜数字含义
            Column({ space: 3 }) {
              Text('现在这档：' + temperatureHint(this.temperature))
                .fontSize(uiFont(12)).fontColor('#333333').lineHeight(uiFont(18)).width('100%')
              Text('低（0.2）几乎每次答案一致；中（0.7）稳定里带点变化；高（1.0）用词更活；' +
                'Max（1.4）联想很野，创意场景好用但事实题容易说错。')
                .fontSize(uiFont(11)).fontColor('#8C8C8C').lineHeight(uiFont(17)).width('100%')
            }
            .width('100%').padding(10)
            .backgroundColor('#F7F9F8').borderRadius(10)
          } else {
            Column({ space: 4 }) {
              Text('这个模型不读温度，档位直接映射为推理强度：低 = low、中 = medium、高 = high、Max = max。' +
                '档位越高，模型思考越久、也越费 token。')
                .fontSize(uiFont(12)).fontColor('#333333').lineHeight(uiFont(18)).width('100%')
              Text('想按 0~2 精确调温度，把服务商换回 deepseek-chat 这类普通对话模型。')
                .fontSize(uiFont(11)).fontColor('#8C8C8C').lineHeight(uiFont(17)).width('100%')
            }
            .width('100%').padding(10)
            .backgroundColor('#F7F9F8').borderRadius(10)
          }

          // 生效状态：换成推理模型时参数语义会变，这里必须说清楚到底发了什么
          Row({ space: 6 }) {
            Column().width(6).height(6).borderRadius(3).flexShrink(0)
              .backgroundColor(this.tempSupported ? '#10B981' : '#D9A05B')
              .margin({ top: 6 })
            Text(ModelCapability.temperatureNote(this.modelName))
              .fontSize(uiFont(11)).lineHeight(uiFont(17)).layoutWeight(1)
              .fontColor(this.tempSupported ? '#8C8C8C' : '#A9764F')
          }
          .width('100%').alignItems(VerticalAlign.Top)
        }
        .width('100%').padding(16)
        .backgroundColor('#FFFFFF').borderRadius(16)
        .shadow({ radius: 16, color: '#0A000000', offsetY: 4 })

        Text(this.tempSupported
          ? '温度只影响对话回答。从便签或「记住…」抽取记忆时固定用 ' + EXTRACT_TEMPERATURE.toFixed(1) +
            '，保证抽出来的是稳定事实，不受这里影响。改完立刻对下一句对话生效，无需重启。'
          : '档位只影响对话回答。抽取记忆固定走最低档（reasoning_effort=low），保证抽出来的是稳定事实。' +
            '改完立刻对下一句对话生效，无需重启。')
          .fontSize(uiFont(11)).fontColor('#B3B3B3').lineHeight(uiFont(17))
          .width('100%').padding({ top: 2, left: 4, right: 4 })
      }
      .width('100%').padding({ left: 16, right: 16, top: 4, bottom: 16 })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
  }
}
