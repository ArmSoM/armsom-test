# ETA-CORE3576 产线功能测试

源代码中的 8 个板端脚本统一放在 `resources/shell/eta-core3576/`，安装后位于 `/opt/armsomtest/shell/eta-core3576/`。功能测试和老化均使用此目录。电脑端 CAN 应答器独立运行。

## 接线与判定

断电装好 NVMe 固态硬盘，按下表接好治具，CN1 和 CN2 同时接好。

| 栏目 | 治具接线 | 通过条件 |
| --- | --- | --- |
| USB | J13 接 U 盘，J14 接鼠标或键盘 | J13 识别为 USB 2.0 或 3.x 存储设备，J14 识别为键鼠设备 |
| 以太网GMAC0 | J7（lan1）、J8（lan2）各接一个交换机端口 | 两口均为 100 Mb/s 全双工 |
| 以太网GMAC1 | J9（lan4）、J10（lan3）各接一个交换机端口，J10 对端须支持千兆 | J9 为 100 Mb/s，J10 为 1000 Mb/s，均为全双工 |
| UART | CN3（UART6）、CN4（UART7）、CN5（UART10）各自短接 2、3 脚（TX、RX） | 三口均能完整回读发送的数据 |
| CAN | 双通道 USBCAN-II，CAN1 固定接 CN1，CAN2 固定接 CN2 | 两个插座分别收到正确应答 |
| M.2 | J15 装 NVMe 固态硬盘 | 能识别 NVMe 设备并读出容量 |
| TFCard | J16 插入 TF 卡 | 能读出容量并成功读取 4 MiB 数据 |
| FAN | J2 接风扇 | 试转 10 秒后停止，人工确认转动和停转 |

四个网口仅检查链路、协商速率和双工状态，无需配置 IP，不做 ping 测试。

## 工位准备

1. Windows 电脑接一台创芯 USBCAN-II 双通道分析仪。关掉占用设备的上位机，启动 `EtaCanFixture.exe`，确认显示 **Channels: 2** 和 **READY 500 kbit/s**。整批测试期间保持窗口运行，按 Ctrl+C 退出。使用其他应答设备时，按下表配置经典 CAN、标准数据帧、正常模式、500 kbit/s，禁用自发自收和循环发送。
2. 将标记为 A 的线固定接 CAN1 和 CN1，B 线固定接 CAN2 和 CN2。两个板端插座的 2 脚接 CANH、3 脚接 CANL、4 脚接 CAN_GND，1 脚 VCAN 不接。两路在板内并联，终端电阻按整条总线两端配置，勿在治具端另行并线。
3. 上电后点击 **一键测试**。不用换线。程序先后检查两个外部应答，任一路失败都会显示在 **报错详情** 里。两个插座共用 can0，程序依据应答器编号定位，不能识别治具插反。单路测试时，空置通道报错属于预期现象。
4. 人工观察 J2 风扇启动并在 10 秒后停止，按实际表现选择 **通过** 或 **不通过**。系统温控保持启用，温度达到阈值后可能再次启动。UART 只短接同一插座的 TX 和 RX，不接供电脚，保留 CN6 调试口。
5. 检查所有栏目。如报主接口启动失败，相关网口未能进入链路测试。老化测试沿用原有操作，独立启动，每项 2 小时。

| 工具通道 | 对应插座 | 板端请求 | 工具应答 |
| --- | --- | --- | --- |
| CAN1 | CN1 | `123#AA55` | `321#55AA` |
| CAN2 | CN2 | `124#A55A` | `322#5AA5` |

程序使用板端的 `iproute2` 和 `can-utils`。独立复测可运行 `sudo bash /opt/armsomtest/shell/eta-core3576/can.sh`。需要手工构建 Windows 应答器时，在 `tools/eta-can-fixture` 中执行 `build.cmd`，将[厂家开发包](https://www.cxcan.com/1.html)的 x64 版 `ControlCAN.dll` 放在 EXE 旁边。程序只响应表中指定的两种请求。界面图片用于辨认板型，接线以板上标记和原理图为准。

## 打包

在 ETA-CORE3576 板上直接运行 qmake 时会自动选择 ETA 脚本。交叉编译或在其他电脑打 ETA 包时，使用 `qmake armsom-test.pro ARMSOM_TEST_BOARD=eta-core3576` 或 `ARMSOM_TEST_BOARD=eta-core3576 dpkg-buildpackage -b -us -uc`。使用独立的构建目录和空的安装目录。ETA 包仅安装 `/opt/armsomtest/shell/eta-core3576/` 下的 8 个脚本。其他 ArmSoM 板型使用默认构建，安装原来的通用脚本。请选择与板型对应的安装包。
