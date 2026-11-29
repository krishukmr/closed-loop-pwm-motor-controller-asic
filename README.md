# closed-loop-pwm-motor-controller-asic
# Closed-Loop PWM Motor Controller with Live Throttle Feedback (RTL-to-GDSII)

**1st Place Winner — VLSI Hackathon 2026 (Problem Statement PS-03)**  
**Team:** Team #31 — Krishu Kumar & Ridha Rastogi  

## Overview
A configurable, closed-loop H-bridge PWM motor controller taken from **Verilog RTL to a routed 45 nm physical layout**[cite: 6, 7, 22]. The controller dynamically regulates motor duty cycle every PWM period using a hardware Proportional-Integral (PI) control loop comparing an APB-configured throttle command against live tachometer feedback[cite: 7, 9]. It includes programmable dead-time insertion, soft-start ramping, slew-rate limiting, and sub-3-cycle hardware fault shutdown[cite: 7, 10].

---

## Architecture & RTL Modules
The design is a single-clock ($100\ \text{MHz}$) synchronous system partitioned into six modular Verilog blocks[cite: 9]:

* **`pwm_top.v`:** Top-level integration and per-period tachometer pulse counter[cite: 9, 23].
* **`apb_interface.v`:** AMBA APB slave register file (9 memory-mapped configuration/status registers)[cite: 9, 10, 23].
* **`feedback_sync.v`:** 2-FF Clock Domain Crossing (CDC) synchronizer + 16-cycle digital debouncer for asynchronous tachometer pulses[cite: 9, 23].
* **`pi_loop.v`:** 3-state FSM (`IDLE`, `COMPUTE`, `UPDATE`) implementing 24-bit signed PI control with integrator anti-windup clamping, slew-rate limiting, and min/max duty clamping[cite: 9, 23].
* **`pwm_core.v`:** 12-bit programmable period counter with double-buffered `active_duty` shadow registers for glitch-free period-boundary updates[cite: 9, 23].
* **`dead_time_gen.v`:** 8-bit programmable dead-time generator ($0\text{–}255$ clock cycles) preventing H-bridge shoot-through[cite: 9, 23].
* **`fault_ctrl.v`:** Synchronized, latched hardware fault protection (`over_current`, `fault_in`) with combinational output gating and linear soft-start duty ramping[cite: 10, 23].

---

## APB Register Map
| Offset | Register | Width | Reset | Description |
| :--- | :--- | :---: | :---: | :--- |
| `0x00` | `CTRL` | 2-bit | `0` | Bit 0: Module Enable \| Bit 1: Clear Fault (1-cycle pulse)[cite: 10] |
| `0x04` | `PERIOD` | 12-bit | `4095` | PWM counter rollover period ($24.41\ \text{kHz}$ @ $100\ \text{MHz}$)[cite: 10] |
| `0x08` | `DEADTIME` | 8-bit | `10` | Complementary output dead-time in clock cycles[cite: 10] |
| `0x0C` | `KP` | 16-bit | `0` | PI Proportional gain[cite: 10] |
| `0x10` | `KI` | 16-bit | `0` | PI Integral gain[cite: 10] |
| `0x14` | `MIN_DUTY` | 12-bit | `0` | Minimum duty cycle clamp[cite: 10] |
| `0x18` | `MAX_DUTY` | 12-bit | `4000` | Maximum duty cycle clamp / soft-start ceiling[cite: 10] |
| `0x1C` | `SLEW_RATE` | 12-bit | `10` | Maximum duty change per PWM period[cite: 10] |
| `0x20` | `THROTTLE` | 12-bit | `0` | Target speed / throttle command[cite: 10] |

---

## Verification (Icarus Verilog & GTKWave)
The testbench (`tb/tb_pwm_top.v`) models a **first-order electro-mechanical motor plant** and speed-dependent **tachometer pulse generator**, alongside automated assertions[cite: 10]:
* **Zero Shoot-Through Monitor:** Continuously asserts `!(PWM_H && PWM_L)` across the entire $2.51\ \text{ms}$ simulation[cite: 10, 11].
* **Closed-Loop Tracking & Soft-Start:** Verifies smooth duty ramping and PI convergence to target throttle ($2500$)[cite: 11].
* **Fault Injection:** Confirms `PWM_H` and `PWM_L` clamp low within $\le 3\ \text{clock cycles}$ ($30\ \text{ns}$) of an `over_current` event and recover via APB fault-clear soft restart[cite: 7, 10, 11].

### Quick Simulation (Open-Source Flow)
```bash
iverilog -o sim.vvp rtl/*.v tb/tb_pwm_top.v
vvp sim.vvp
gtkwave pwm_system_tb.vcd
```[cite: 11]

---

## ASIC Implementation Summary (45 nm GPDK045)
Synthesized in **Cadence Genus 21.14** and placed & routed in **Cadence Innovus 21.15** targeting `slow_vdd1v2` ($1.08\ \text{V},\ 125^\circ\text{C}$) at **$100\ \text{MHz}$**[cite: 6, 12, 16]:

| Metric | Result |
| :--- | :--- |
| **Target Clock Frequency** | $100\ \text{MHz}$ ($10\ \text{ns}$ period)[cite: 12] |
| **Worst Negative Slack (WNS)** | $+5.008\ \text{ns}$ (Setup MET)[cite: 7, 13] |
| **Synthesized Gate / Cell Count** | $1,868\ \text{cells}$ ($\approx 5,410\ \text{NAND2 eq. gates}$, $268\ \text{FFs}$)[cite: 7, 13] |
| **Synthesized Cell Area** | $5,549.98\ \mu\text{m}^2$[cite: 13] |
| **Total Power (Synthesis)** | $281.35\ \mu\text{W}$ ($230.04\ \mu\text{W}$ internal, $51.12\ \mu\text{W}$ switching, $192.3\ \text{nW}$ leakage)[cite: 15, 16] |
| **Post-Route Instance Count** | $2,025\ \text{instances}$ (including $116$ CTS clock buffers)[cite: 16] |
| **Core Area / Chip Area** | $9,250.42\ \mu\text{m}^2$ ($96.2 \times 96.2\ \mu\text{m}$) / $13,513.94\ \mu\text{m}^2$[cite: 16] |
| **Core Utilization** | $63.42\%$[cite: 7, 16] |
| **Total Routed Wire Length** | $28,739.29\ \mu\text{m}$ across Metal1–Metal7 (Metal10/11 power rings)[cite: 16, 17] |
| **Connectivity Check** | `0 opens`, `0 shorts`[cite: 18] |

---

## Known Limitations & Future Work
* **Power Ring DRC:** 4 parallel-run-length spacing violations on `Metal10/Metal11` `VDD/VSS` rings (signal routing is DRC-clean); resolvable by widening ring spacing in `addRing`[cite: 18, 22].
* **Latency Optimization:** Triggering the PI FSM one cycle after `period_sync` will reduce feedback-to-duty latency from $2\text{–}3$ PWM periods to $< 1$ PWM period[cite: 21, 22].
* **Sign-Off:** Add feedback-loss/mid-operation reset fault tests, SDF-annotated gate-level simulation, and multi-corner STA[cite: 22].
