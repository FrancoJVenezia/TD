"""Verificación compacta para agentes de IA: lint estático + corrida headless.

Uso:  python tools/ai/verificar.py [escena.tscn] [--solo-lint]
Imprime "OK" o una línea por problema (archivo:línea, mensaje, arreglo sugerido).
"""
import json
import os
import subprocess
import sys
from pathlib import Path

AQUI = Path(__file__).resolve().parent
PROYECTO = AQUI.parent.parent
GODOT = os.environ.get(
    "GODOT_BIN",
    r"F:\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe",
)


def correr(args: list[str]) -> dict:
    p = subprocess.run(
        [sys.executable, *args], capture_output=True, text=True, encoding="utf-8", errors="replace"
    )
    try:
        return json.loads(p.stdout)
    except json.JSONDecodeError:
        return {"diagnostics": [{"severity": "error", "message": (p.stdout + p.stderr).strip()[-800:]}]}


def mostrar(etapa: str, res: dict) -> int:
    n = 0
    for d in res.get("diagnostics", []):
        if d.get("severity") == "info":
            continue
        n += 1
        lugar = f"{d.get('file') or '?'}:{d.get('line') or '?'}"
        linea = f"[{etapa}:{d.get('severity')}] {lugar} {d.get('message', '').strip()}"
        fix = (d.get("suggested_fix") or "").strip()
        if fix:
            linea += f"\n    arreglo: {fix}"
        print(linea)
    return n


def main() -> int:
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    solo_lint = "--solo-lint" in sys.argv
    errores = mostrar("lint", correr([str(AQUI / "lint_project.py"), str(PROYECTO)]))
    if not solo_lint:
        cmd = [str(AQUI / "run_project.py"), str(PROYECTO), *args[:1],
               "--quit-after", "120", "--timeout", "60", "--godot-bin", GODOT]
        errores += mostrar("run", correr(cmd))
    if errores == 0:
        print("OK")
    return 1 if errores else 0


if __name__ == "__main__":
    sys.exit(main())
