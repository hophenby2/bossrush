#!/usr/bin/env python3
"""从冻结的校准/验证结果生成五卡说明与范围图。"""
from pathlib import Path
import json
import numpy as np

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]


def main():
    training = json.loads((HERE / 'calibration_training_20261207.json').read_text())
    validation = json.loads((HERE / 'calibration_validation_20261207.json').read_text())
    assert training['config_sha256'] == validation['config_sha256']
    import matplotlib
    matplotlib.use('Agg')
    import matplotlib.pyplot as plt
    from matplotlib.font_manager import FontProperties, fontManager
    font = Path('/System/Library/Fonts/Supplemental/Arial Unicode.ttf')
    if font.exists():
        fontManager.addfont(str(font))
        plt.rcParams['font.family'] = FontProperties(fname=str(font)).get_name()
    plt.rcParams['axes.unicode_minus'] = False
    fig, ax = plt.subplots(figsize=(11, 5.8), layout='constrained')
    for shift, rows, label, color, marker in [
        (-.2, training['baseline_summary'], '原生五次 · 旧参数', '#9a9a9a', 's'),
        (0, training['calibrated_summary'], '校准五次 · V2.1', '#2166ac', 'o'),
        (.2, validation['calibrated_summary'], '冻结后新增三次 · V2.1', '#bd682a', 'D'),
    ]:
        values = np.array([r['median'] for r in rows])
        errors = np.array([[r['median'] - r['min'] for r in rows], [r['max'] - r['median'] for r in rows]])
        ax.errorbar(values, np.arange(5) + shift, xerr=errors, fmt=marker, color=color,
                    label=label, capsize=4, markersize=7, elinewidth=1.5)
    ax.set_yticks(np.arange(5), [r['name'] for r in training['calibrated_summary']])
    ax.invert_yaxis(); ax.set_xlim(0, 565); ax.grid(axis='x', alpha=.22)
    ax.set_xlabel('板底相对压力分（点为中位数，横线为种子范围；不是难度倍数）')
    ax.set_title('同一原生输入，只调整散布折算尺度 28 → 112\n前四张中央微避；神德全宽择位', pad=18)
    ax.legend(loc='lower right')
    fig.savefig(HERE / 'calibration_reference_20261207.png', dpi=170); plt.close(fig)
    table = []
    for old, new, valid in zip(training['baseline_summary'], training['calibrated_summary'], validation['calibrated_summary']):
        table.append(f"| {new['name']} | {old['median']:.2f} | {new['median']:.2f}（{new['min']:.2f}～{new['max']:.2f}） | {valid['median']:.2f}（{valid['min']:.2f}～{valid['max']:.2f}） |")
    candidates = []
    for c in training['candidates']:
        candidates.append(f"| {c['reading_span']} | " + ' / '.join(f'{v:.1f}' for v in c['medians']) +
                          f" | {min(c['adjacent_ratios']):.3f} |")
    template = (HERE / 'calibration_report.template.md').read_text()
    (ROOT / '威胁度V2.1五卡校准报告.md').write_text(template.replace('@@RESULTS@@', '\n'.join(table)).replace('@@CANDIDATES@@', '\n'.join(candidates)))


if __name__ == '__main__':
    main()
