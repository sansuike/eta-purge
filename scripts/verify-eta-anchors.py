#!/usr/bin/env python3
"""检查 Eta APK 的字符串锚点是否仍唯一，并打印当前混淆后的方法描述符。

用法：
    pip install androguard
    python3 scripts/verify-eta-anchors.py /path/to/Eta-v4.0.2.apk

输出可用于更新 app/src/main/java/io/github/etapurge/hook/TargetResolver.java 里的 KNOWN_402。
"""
import sys
import zipfile
import logging

ANCHORS = {
    "prompt.messages": [["<identity>", "<principles>"], ["memory_get", "skills_read"], ["app_functions", "<tool_routing>"]],
    "retry.complete": [["已重试", "已保留此前完成的工具结果"]],
    "compaction.compact": [["CONTEXT_CHECKPOINT_FAILED", "CONTEXT_SUMMARY_FAILED"], ["CONTEXT_CHECKPOINT_FAILED"]],
    "permission.permissions": [[
        "agent_terminal_tools",
        "agent_browser_tools",
        "agent_subagent_enabled",
    ]],
    "subagent.envelope": [["delegation_depth: 1/1"]],
}

KNOWN_402 = {
    "prompt.messages": "Lnu;->a(Lsp;Ld66;Lzn;ZLli5;Lcp6;Ljava/lang/String;Lrj;Ljava/util/Set;)Lwu3;",
    "retry.complete": "Ldf7;->h(ILba5;Lou;Lzu;Ld8;Lkn;Li5;)Ldr;",
    "compaction.compact": "Ldi;->a(Ldi;I)V",
    "permission.permissions": "Lcg2;->X(Landroid/content/SharedPreferences;)Lxw;",
    "subagent.envelope": "Lv15;->C(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;ZZZZLcp6;)Ljava/lang/String;",
}


def dex_descriptor(method):
    cls = method.get_class_name()
    name = method.get_name()
    desc = method.get_descriptor()
    proto, ret = desc.split(")", 1)
    return f"{cls}->{name}{proto.replace(' ', '')}){ret}"


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        return 2
    apk = sys.argv[1]
    try:
        from androguard.core.dex import DEX
    except Exception:
        print("需要 androguard: pip install androguard")
        return 2
    logging.disable(logging.CRITICAL)

    z = zipfile.ZipFile(apk)
    dex_names = [n for n in z.namelist() if n.endswith(".dex")]
    found = {k: set() for k in ANCHORS}
    flat_subagent = False
    all_needles = sorted({n for groups in ANCHORS.values() for g in groups for n in g} | {"SUBAGENT_TOOL_FORBIDDEN"})
    for dn in dex_names:
        d = DEX(z.read(dn))
        for c in d.get_classes():
            for m in c.get_methods():
                code = m.get_code()
                if code is None:
                    continue
                try:
                    insns = list(code.get_bc().get_instructions())
                except Exception:
                    continue
                strings = set()
                for ins in insns:
                    if ins.get_name() in ("const-string", "const-string/jumbo"):
                        out = ins.get_output()
                        for needle in all_needles:
                            if needle in out:
                                strings.add(needle)
                if "SUBAGENT_TOOL_FORBIDDEN" in strings:
                    flat_subagent = True
                for key, groups in ANCHORS.items():
                    if any(all(n in strings for n in g) for g in groups):
                        found[key].add(dex_descriptor(m))

    ok = True
    for key, groups in ANCHORS.items():
        hits = sorted(found[key])
        if key == "permission.permissions":
            hits = [h for h in hits if "(Landroid/content/SharedPreferences;)" in h]
        elif key == "compaction.compact":
            hits = [h for h in hits if h.endswith(")V")]
        if key == "subagent.envelope" and not hits and flat_subagent:
            print(f"[SKIP/FLAT] {key}: 检测到 Eta Flat 单层 SubagentProfile，无需旧版信封")
            continue
        state = "OK" if len(hits) == 1 else "CHECK"
        if len(hits) != 1:
            ok = False
        print(f"[{state}] {key}: anchors={groups}")
        for h in hits:
            mark = " (known v4.0.2)" if h == KNOWN_402.get(key) else ""
            print(f"    {h}{mark}")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
