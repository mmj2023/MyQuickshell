.pragma library

function hexColor(red, green, blue) {
    return "#" + [red, green, blue].map(value =>
        Math.max(0, Math.min(255, Math.round(Number(value))))
            .toString(16).padStart(2, "0")
    ).join("");
}

function colorFor(index, palette) {
    index = Math.max(0, Math.min(255, Math.floor(Number(index))));
    if (index < 16)
        return palette[index] || palette[7] || "";

    let red;
    let green;
    let blue;
    if (index >= 232) {
        red = green = blue = 8 + (index - 232) * 10;
    } else {
        const levels = [0, 95, 135, 175, 215, 255];
        const colorIndex = index - 16;
        red = levels[Math.floor(colorIndex / 36)];
        green = levels[Math.floor((colorIndex % 36) / 6)];
        blue = levels[colorIndex % 6];
    }
    return hexColor(red, green, blue);
}

function rgbColor(red, green, blue) {
    return hexColor(red, green, blue);
}

function parseOutput(value, maxColumns, palette, initialForeground,
        defaultForeground, defaultBackground) {
    const raw = String(value || "")
        .replace(/\u001b\][^\u0007]*(?:\u0007|\u001b\\)/g, "")
        .replace(/\u001b[P^_X][\s\S]*?\u001b\\/g, "")
        .replace(/\r\n/g, "\n")
        .replace(/\r/g, "\n");
    const columns = Math.max(1, Math.min(500, Math.floor(Number(maxColumns) || 100)));
    const sgrSequence = /\u001b\[([0-?]*)([ -/]*)([@-~])/g;
    const resetForeground = initialForeground || "";
    const terminalForeground = defaultForeground || palette[7] || "";
    const terminalBackground = defaultBackground || palette[0] || "";
    const state = {
        foreground: resetForeground,
        background: "",
        bold: false,
        italic: false,
        underline: false,
        inverse: false
    };
    const rows = [[]];
    let column = 0;

    function nextRow() {
        rows.push([]);
        column = 0;
    }

    function writeCharacter(character) {
        if (column >= columns)
            nextRow();

        const foreground = state.inverse
            ? (state.background || terminalBackground) : state.foreground;
        const background = state.inverse
            ? (state.foreground || terminalForeground) : state.background;
        const segments = rows[rows.length - 1];
        const previous = segments.length ? segments[segments.length - 1] : null;
        if (previous && previous.foreground === foreground
                && previous.background === background && previous.bold === state.bold
                && previous.italic === state.italic && previous.underline === state.underline) {
            previous.text += character;
        } else {
            segments.push({
                text: character,
                foreground: foreground,
                background: background,
                bold: state.bold,
                italic: state.italic,
                underline: state.underline
            });
        }
        column++;
    }

    function writeText(text) {
        for (const character of text) {
            if (character === "\n") {
                nextRow();
            } else if (character === "\t") {
                const spaces = 8 - (column % 8);
                for (let index = 0; index < spaces; index++)
                    writeCharacter(" ");
            } else if (character >= " ") {
                writeCharacter(character);
            }
        }
    }

    function applyCode(code) {
        if (code === 0) {
            state.foreground = resetForeground;
            state.background = "";
            state.bold = false;
            state.italic = false;
            state.underline = false;
            state.inverse = false;
        } else if (code === 1) {
            state.bold = true;
        } else if (code === 22) {
            state.bold = false;
        } else if (code === 3) {
            state.italic = true;
        } else if (code === 23) {
            state.italic = false;
        } else if (code === 4) {
            state.underline = true;
        } else if (code === 24) {
            state.underline = false;
        } else if (code === 7) {
            state.inverse = true;
        } else if (code === 27) {
            state.inverse = false;
        } else if (code === 39) {
            state.foreground = resetForeground;
        } else if (code === 49) {
            state.background = "";
        } else if (code >= 30 && code <= 37) {
            state.foreground = colorFor(code - 30, palette);
        } else if (code >= 90 && code <= 97) {
            state.foreground = colorFor(code - 90 + 8, palette);
        } else if (code >= 40 && code <= 47) {
            state.background = colorFor(code - 40, palette);
        } else if (code >= 100 && code <= 107) {
            state.background = colorFor(code - 100 + 8, palette);
        }
    }

    function applySgr(parameters) {
        const codes = parameters === ""
            ? ["0"]
            : parameters.split(";");
        for (let index = 0; index < codes.length; index++) {
            const parts = codes[index].split(":");
            const code = Number(parts[0]);
            if ((code === 38 || code === 48) && parts.length > 1) {
                const color = parts[1] === "5"
                    ? colorFor(parts[2], palette)
                    : (parts[1] === "2"
                        ? rgbColor(parts[parts.length - 3], parts[parts.length - 2], parts[parts.length - 1])
                        : "");
                if (color) {
                    if (code === 38)
                        state.foreground = color;
                    else
                        state.background = color;
                }
            } else if (code === 38 || code === 48) {
                const isForeground = code === 38;
                if (Number(codes[index + 1]) === 5 && index + 2 < codes.length) {
                    const color = colorFor(codes[index + 2], palette);
                    if (isForeground)
                        state.foreground = color;
                    else
                        state.background = color;
                    index += 2;
                } else if (Number(codes[index + 1]) === 2 && index + 4 < codes.length) {
                    const color = rgbColor(codes[index + 2], codes[index + 3], codes[index + 4]);
                    if (isForeground)
                        state.foreground = color;
                    else
                        state.background = color;
                    index += 4;
                }
            } else {
                applyCode(code === 0 || codes[index] === "" ? 0 : code);
            }
        }
    }

    let position = 0;
    let match;
    while ((match = sgrSequence.exec(raw)) !== null) {
        writeText(raw.slice(position, match.index));
        if (match[3] === "m")
            applySgr(match[1]);
        position = sgrSequence.lastIndex;
    }
    writeText(raw.slice(position));
    return rows;
}
