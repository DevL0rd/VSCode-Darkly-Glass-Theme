#!/usr/bin/env python3

import argparse
import json
import os
import tempfile
from dataclasses import dataclass
from pathlib import Path


MANAGED = {
    "workbench.colorTheme": "Darkly Glass",
    "window.controlsStyle": "custom",
}


@dataclass
class Token:
    kind: str
    value: str
    start: int
    end: int
    depth: int


def tokenize_jsonc(source: str) -> list[Token]:
    tokens: list[Token] = []
    index = 0
    depth = 0
    length = len(source)

    while index < length:
        char = source[index]
        if char.isspace():
            index += 1
            continue
        if source.startswith("//", index):
            newline = source.find("\n", index + 2)
            index = length if newline == -1 else newline + 1
            continue
        if source.startswith("/*", index):
            closing = source.find("*/", index + 2)
            if closing == -1:
                raise ValueError("Unterminated block comment in settings.json")
            index = closing + 2
            continue
        if char == '"':
            start = index
            index += 1
            escaped = False
            while index < length:
                current = source[index]
                if escaped:
                    escaped = False
                elif current == "\\":
                    escaped = True
                elif current == '"':
                    index += 1
                    break
                index += 1
            else:
                raise ValueError("Unterminated string in settings.json")
            raw = source[start:index]
            tokens.append(Token("string", json.loads(raw), start, index, depth))
            continue
        if char in "{}[]:,":
            token_depth = depth
            if char in "}]":
                depth -= 1
                token_depth = depth
            tokens.append(Token(char, char, index, index + 1, token_depth))
            if char in "{[":
                depth += 1
            index += 1
            continue

        start = index
        while index < length and not source[index].isspace() and source[index] not in "{}[]:,":
            if source.startswith("//", index) or source.startswith("/*", index):
                break
            index += 1
        tokens.append(Token("literal", source[start:index], start, index, depth))

    return tokens


def find_property(source: str, key: str):
    tokens = tokenize_jsonc(source)
    for index, token in enumerate(tokens):
        if token.kind != "string" or token.depth != 1 or token.value != key:
            continue
        if index + 2 >= len(tokens) or tokens[index + 1].kind != ":":
            continue
        value = tokens[index + 2]
        if value.depth != 1:
            continue
        following = tokens[index + 3] if index + 3 < len(tokens) else None
        previous = tokens[index - 1] if index > 0 else None
        return tokens, index, token, value, previous, following
    return tokens, None, None, None, None, None


def get_string_property(source: str, key: str):
    _, index, _, value, _, _ = find_property(source, key)
    if index is None:
        return False, None
    if value.kind != "string":
        raise ValueError(f'Expected "{key}" to contain a string value')
    return True, value.value


def set_string_property(source: str, key: str, value: str) -> str:
    tokens, index, _, value_token, _, _ = find_property(source, key)
    encoded = json.dumps(value, ensure_ascii=False)
    if index is not None:
        if value_token.kind != "string":
            raise ValueError(f'Expected "{key}" to contain a string value')
        return source[: value_token.start] + encoded + source[value_token.end :]

    closing = next((token for token in reversed(tokens) if token.kind == "}" and token.depth == 0), None)
    opening = next((token for token in tokens if token.kind == "{" and token.depth == 0), None)
    if closing is None or opening is None:
        raise ValueError("settings.json does not contain a top-level object")

    top_level_properties = [
        token
        for position, token in enumerate(tokens)
        if token.kind == "string"
        and token.depth == 1
        and position + 1 < len(tokens)
        and tokens[position + 1].kind == ":"
    ]
    indentation = "  "
    if top_level_properties:
        line_start = source.rfind("\n", 0, top_level_properties[0].start) + 1
        candidate = source[line_start : top_level_properties[0].start]
        if candidate.strip() == "":
            indentation = candidate

    before_close = source[: closing.start]
    after_close = source[closing.start :]
    if not top_level_properties:
        insertion = f'\n{indentation}{json.dumps(key)}: {encoded}\n'
        return before_close.rstrip() + insertion + after_close

    significant = [token for token in tokens if token.end <= closing.start]
    last_token = significant[-1]
    if last_token.kind != ",":
        before_close = before_close[: last_token.end] + "," + before_close[last_token.end :]
    insertion = f'\n{indentation}{json.dumps(key)}: {encoded}\n'
    return before_close.rstrip() + insertion + after_close


def delete_property(source: str, key: str) -> str:
    tokens, index, key_token, value_token, previous, following = find_property(source, key)
    if index is None:
        return source

    line_start = source.rfind("\n", 0, key_token.start) + 1
    if source[line_start:key_token.start].strip():
        line_start = key_token.start

    if following is not None and following.kind == "," and following.depth == 1:
        end = following.end
        newline = source.find("\n", end)
        if newline != -1 and source[end:newline].strip() == "":
            end = newline + 1
        return source[:line_start] + source[end:]

    if previous is not None and previous.kind == "," and previous.depth == 1:
        return source[: previous.start] + source[value_token.end :]

    return source[:line_start] + source[value_token.end :]


def atomic_write(path: Path, source: str):
    path.parent.mkdir(parents=True, exist_ok=True)
    descriptor, temporary_name = tempfile.mkstemp(prefix=".darkly-glass-settings.", dir=path.parent)
    temporary = Path(temporary_name)
    try:
        with os.fdopen(descriptor, "w", encoding="utf-8") as output:
            output.write(source)
        if path.exists():
            os.chmod(temporary, path.stat().st_mode)
        os.replace(temporary, path)
    finally:
        if temporary.exists():
            temporary.unlink()


def install(settings_path: Path, state_path: Path, adopt_legacy: bool):
    source = settings_path.read_text(encoding="utf-8") if settings_path.exists() else "{}\n"

    if not state_path.exists():
        state = {"version": 1, "settings": {}}
        for key, installed_value in MANAGED.items():
            present, previous_value = get_string_property(source, key)
            if adopt_legacy and present and previous_value == installed_value:
                present, previous_value = False, None
            state["settings"][key] = {
                "present": present,
                "value": previous_value,
                "installedValue": installed_value,
            }
        state_path.parent.mkdir(parents=True, exist_ok=True)
        atomic_write(state_path, json.dumps(state, indent=2) + "\n")

    for key, value in MANAGED.items():
        source = set_string_property(source, key, value)
    atomic_write(settings_path, source)


def uninstall(settings_path: Path, state_path: Path):
    if not state_path.exists() or not settings_path.exists():
        return

    state = json.loads(state_path.read_text(encoding="utf-8"))
    source = settings_path.read_text(encoding="utf-8")

    for key, metadata in state.get("settings", {}).items():
        present, current_value = get_string_property(source, key)
        if not present or current_value != metadata.get("installedValue"):
            print(f'Preserving user-modified setting "{key}"')
            continue
        if metadata.get("present"):
            source = set_string_property(source, key, metadata.get("value"))
        else:
            source = delete_property(source, key)

    atomic_write(settings_path, source)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("mode", choices=("install", "uninstall"))
    parser.add_argument("--settings", required=True, type=Path)
    parser.add_argument("--state", required=True, type=Path)
    parser.add_argument("--adopt-legacy", action="store_true")
    arguments = parser.parse_args()

    if arguments.mode == "install":
        install(arguments.settings, arguments.state, arguments.adopt_legacy)
    else:
        uninstall(arguments.settings, arguments.state)


if __name__ == "__main__":
    main()
