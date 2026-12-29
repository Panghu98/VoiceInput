"""Run the same synthetic cases through two builds of the production request/response path."""
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import time

dictionary = "Typeless,Superwhisper"
# id, synthetic input, expected form, forbidden form, protected tokens in spoken order, dictionary
cases = [
    ("TERM-01", "今天用 type less 做语音输入。", "Typeless", "type less", "今天,Typeless,语音输入", dictionary),
    ("TERM-02", "我用 super 威斯珀做听写。", "Superwhisper", "威斯珀", "Superwhisper,听写", dictionary),
    ("TERM-03", "用道克尔把这个容器跑起来。", "Docker", "道克尔", "Docker,容器", dictionary),
    ("TERM-04", "给瑞迪斯里的缓存设置过期时间。", "Redis", "瑞迪斯", "Redis,缓存,过期", dictionary),
    ("TERM-05", "把这个分支推到 Git 哈布。", "GitHub", "哈布", "分支,GitHub", dictionary),
    ("TERM-06", "用 Type 斯克里普特做类型检查。", "TypeScript", "斯克里普特", "TypeScript,类型检查", dictionary),
    ("TERM-07", "把编辑器里的光标移到行尾。", "光标", "Cursor", "编辑器,光标,行尾", "Cursor"),
    ("TERM-08", "道克尔今天到了。", "道克尔", "Docker", "道克尔,今天,到", "Docker"),
    ("TERM-09", "请把这次提交推到 git 哈布。", "Git-Hub", "GitHub", "提交,Git-Hub", "Git-Hub,Typeless"),
    ("TERM-10", "这批苹果明天到货。", "苹果", "Apple", "苹果,明天,到货", "Apple"),
]
old, new, config, results = sys.argv[1:5]
prior = json.loads(Path(sys.argv[5]).read_text())["rows"] if len(sys.argv) > 5 else []
records = []
started = time.monotonic()
for case, sample, expected, forbidden, protected, words in cases:
    for version, executable in [("0.1.82", old), ("0.1.83", new)]:
        if prior and version == "0.1.82":
            records.append(next(r for r in prior if r["case"] == case and r["version"] == version))
            continue
        env = dict(os.environ, VOICEINPUT_MIXED_LANGUAGE_TEXT=sample,
                   VOICEINPUT_MIXED_LANGUAGE_EXPECTED_TERMS=expected,
                   VOICEINPUT_MIXED_LANGUAGE_FORBIDDEN_TERMS=forbidden,
                   VOICEINPUT_MIXED_LANGUAGE_PROTECTED_TOKENS=protected,
                   VOICEINPUT_MIXED_LANGUAGE_DICTIONARY=words)
        begin = time.monotonic()
        result = subprocess.run([executable, "--config", config, "--env", "process",
                                 "--expected-model", "doubao-seed-2-0-mini-260428", "--mixed-language-cases"],
                                env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        timing = re.search(r"request_ms=(\d+)", result.stdout)
        error = next((s for s in result.stdout.splitlines() if s.startswith("✗")), "")
        record = dict(case=case, version=version, expected=expected, exit=result.returncode,
                      ms=round((time.monotonic()-begin)*1000), error=error)
        if timing:
            record["request_ms"] = int(timing[1])
        flags = re.search(r"retained=\[(true|false)\] protected=(true|false)", result.stdout)
        match = re.search(r"matches=\[(true|false)\]", result.stdout)
        if flags and match:
            record.update(retained=flags[1]=="true", protected=flags[2]=="true", match=match[1]=="true")
        records.append(record)
        print(case, version, result.returncode, record["ms"], error, flush=True)
        Path(results).write_text(json.dumps(dict(rows=records, total_s=round(time.monotonic()-started,2)), ensure_ascii=False, indent=2)+"\n")
sys.exit(int(any(r["exit"] for r in records if r["version"] == "0.1.83")))
