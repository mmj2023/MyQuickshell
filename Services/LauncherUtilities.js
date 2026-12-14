.pragma library

const UNIT_DEFINITIONS = [
  {
    dimension: "length", name: "mm",
    aliases: ["mm", "millimeter", "millimeters", "millimetre", "millimetres"],
    scale: 0.001
  },
  {
    dimension: "length", name: "cm",
    aliases: ["cm", "centimeter", "centimeters", "centimetre", "centimetres"],
    scale: 0.01
  },
  { dimension: "length", name: "m", aliases: ["m", "meter", "meters", "metre", "metres"], scale: 1 },
  {
    dimension: "length", name: "km",
    aliases: ["km", "kilometer", "kilometers", "kilometre", "kilometres"],
    scale: 1000
  },
  { dimension: "length", name: "in", aliases: ["in", "inch", "inches"], scale: 0.0254 },
  { dimension: "length", name: "ft", aliases: ["ft", "foot", "feet"], scale: 0.3048 },
  { dimension: "length", name: "yd", aliases: ["yd", "yard", "yards"], scale: 0.9144 },
  { dimension: "length", name: "mi", aliases: ["mi", "mile", "miles"], scale: 1609.344 },
  { dimension: "mass", name: "mg", aliases: ["mg", "milligram", "milligrams"], scale: 0.000001 },
  { dimension: "mass", name: "g", aliases: ["g", "gram", "grams"], scale: 0.001 },
  { dimension: "mass", name: "kg", aliases: ["kg", "kilogram", "kilograms"], scale: 1 },
  { dimension: "mass", name: "t", aliases: ["t", "tonne", "tonnes", "metric ton", "metric tons"], scale: 1000 },
  { dimension: "mass", name: "oz", aliases: ["oz", "ounce", "ounces"], scale: 0.028349523125 },
  { dimension: "mass", name: "lb", aliases: ["lb", "lbs", "pound", "pounds"], scale: 0.45359237 },
  {
    dimension: "volume", name: "mL",
    aliases: ["ml", "milliliter", "milliliters", "millilitre", "millilitres"],
    scale: 0.001
  },
  { dimension: "volume", name: "L", aliases: ["l", "liter", "liters", "litre", "litres"], scale: 1 },
  { dimension: "volume", name: "cup", aliases: ["cup", "cups"], scale: 0.2365882365 },
  { dimension: "volume", name: "gal", aliases: ["gal", "gallon", "gallons"], scale: 3.785411784 },
  { dimension: "time", name: "ms", aliases: ["ms", "millisecond", "milliseconds"], scale: 0.001 },
  { dimension: "time", name: "s", aliases: ["s", "sec", "secs", "second", "seconds"], scale: 1 },
  { dimension: "time", name: "min", aliases: ["min", "mins", "minute", "minutes"], scale: 60 },
  { dimension: "time", name: "h", aliases: ["h", "hr", "hrs", "hour", "hours"], scale: 3600 },
  { dimension: "time", name: "day", aliases: ["d", "day", "days"], scale: 86400 },
  { dimension: "time", name: "week", aliases: ["wk", "week", "weeks"], scale: 604800 },
  { dimension: "temperature", name: "°C", aliases: ["c", "°c", "degc", "celsius"] },
  { dimension: "temperature", name: "°F", aliases: ["f", "°f", "degf", "fahrenheit"] },
  { dimension: "temperature", name: "K", aliases: ["k", "kelvin"] },
  { dimension: "data", name: "B", aliases: ["b", "byte", "bytes"], scale: 1 },
  { dimension: "data", name: "kB", aliases: ["kb", "kilobyte", "kilobytes"], scale: 1000 },
  { dimension: "data", name: "MB", aliases: ["mb", "megabyte", "megabytes"], scale: 1000000 },
  { dimension: "data", name: "GB", aliases: ["gb", "gigabyte", "gigabytes"], scale: 1000000000 },
  { dimension: "data", name: "TB", aliases: ["tb", "terabyte", "terabytes"], scale: 1000000000000 },
  { dimension: "data", name: "KiB", aliases: ["kib", "kibibyte", "kibibytes"], scale: 1024 },
  { dimension: "data", name: "MiB", aliases: ["mib", "mebibyte", "mebibytes"], scale: 1048576 },
  { dimension: "data", name: "GiB", aliases: ["gib", "gibibyte", "gibibytes"], scale: 1073741824 },
  { dimension: "data", name: "TiB", aliases: ["tib", "tebibyte", "tebibytes"], scale: 1099511627776 },
  { dimension: "speed", name: "m/s", aliases: ["m/s", "mps", "meters per second", "metres per second"], scale: 1 },
  {
    dimension: "speed", name: "km/h",
    aliases: ["km/h", "kph", "kilometers per hour", "kilometres per hour"],
    scale: 1 / 3.6
  },
  { dimension: "speed", name: "mph", aliases: ["mph", "mi/h", "miles per hour"], scale: 0.44704 },
  { dimension: "energy", name: "J", aliases: ["j", "joule", "joules"], scale: 1 },
  { dimension: "energy", name: "kJ", aliases: ["kj", "kilojoule", "kilojoules"], scale: 1000 },
  { dimension: "energy", name: "cal", aliases: ["cal", "calorie", "calories"], scale: 4.184 },
  { dimension: "energy", name: "kcal", aliases: ["kcal", "kilocalorie", "kilocalories"], scale: 4184 },
  { dimension: "energy", name: "Wh", aliases: ["wh", "watt hour", "watt hours"], scale: 3600 },
  { dimension: "energy", name: "kWh", aliases: ["kwh", "kilowatt hour", "kilowatt hours"], scale: 3600000 },
  { dimension: "power", name: "W", aliases: ["w", "watt", "watts"], scale: 1 },
  { dimension: "power", name: "kW", aliases: ["kw", "kilowatt", "kilowatts"], scale: 1000 },
  { dimension: "pressure", name: "Pa", aliases: ["pa", "pascal", "pascals"], scale: 1 },
  { dimension: "pressure", name: "kPa", aliases: ["kpa", "kilopascal", "kilopascals"], scale: 1000 },
  { dimension: "pressure", name: "bar", aliases: ["bar", "bars"], scale: 100000 },
  { dimension: "pressure", name: "psi", aliases: ["psi"], scale: 6894.757293168 }
]

const SYMBOLS = [
  ["😀", "Grinning face", "Faces", "happy smile grin"],
  ["😃", "Grinning face with big eyes", "Faces", "happy smile"],
  ["😄", "Grinning face with smiling eyes", "Faces", "happy smile laugh"],
  ["😁", "Beaming face", "Faces", "happy smile grin"],
  ["😆", "Grinning squinting face", "Faces", "laugh happy"],
  ["😅", "Grinning face with sweat", "Faces", "nervous laugh"],
  ["😂", "Face with tears of joy", "Faces", "laugh funny cry"],
  ["🙂", "Slightly smiling face", "Faces", "smile happy"],
  ["😉", "Winking face", "Faces", "wink"],
  ["😊", "Smiling face with smiling eyes", "Faces", "blush happy"],
  ["😍", "Heart eyes", "Faces", "love heart"],
  ["🥰", "Smiling face with hearts", "Faces", "love heart"],
  ["😘", "Face blowing a kiss", "Faces", "kiss love"],
  ["😎", "Smiling face with sunglasses", "Faces", "cool"],
  ["🤔", "Thinking face", "Faces", "think hmm"],
  ["🤗", "Hugging face", "Faces", "hug"],
  ["🤩", "Star struck", "Faces", "star excited"],
  ["🥳", "Partying face", "Faces", "party birthday"],
  ["😴", "Sleeping face", "Faces", "sleep tired"],
  ["😭", "Loudly crying face", "Faces", "sad cry tears"],
  ["😡", "Enraged face", "Faces", "angry"],
  ["🙏", "Folded hands", "People", "please thanks pray"],
  ["👏", "Clapping hands", "People", "clap applause"],
  ["👍", "Thumbs up", "People", "like yes approve"],
  ["👎", "Thumbs down", "People", "dislike no"],
  ["👋", "Waving hand", "People", "hello goodbye wave"],
  ["💪", "Flexed biceps", "People", "strong strength"],
  ["❤️", "Red heart", "Symbols", "love heart"],
  ["🧡", "Orange heart", "Symbols", "love heart"],
  ["💛", "Yellow heart", "Symbols", "love heart"],
  ["💚", "Green heart", "Symbols", "love heart"],
  ["💙", "Blue heart", "Symbols", "love heart"],
  ["💜", "Purple heart", "Symbols", "love heart"],
  ["🖤", "Black heart", "Symbols", "love heart"],
  ["💔", "Broken heart", "Symbols", "sad love"],
  ["✨", "Sparkles", "Symbols", "star shine magic"],
  ["⭐", "Star", "Symbols", "favorite rating"],
  ["🔥", "Fire", "Nature", "hot flame"],
  ["🎉", "Party popper", "Activities", "celebrate party"],
  ["🎂", "Birthday cake", "Food", "birthday"],
  ["☀️", "Sun", "Nature", "weather sunny"],
  ["🌙", "Crescent moon", "Nature", "night sleep"],
  ["🌈", "Rainbow", "Nature", "weather color"],
  ["☁️", "Cloud", "Nature", "weather"],
  ["🐱", "Cat face", "Animals", "pet feline"],
  ["🐶", "Dog face", "Animals", "pet canine"],
  ["🐼", "Panda", "Animals", "bear"],
  ["🦊", "Fox", "Animals"],
  ["🐸", "Frog", "Animals"],
  ["🦄", "Unicorn", "Animals", "magic"],
  ["🐢", "Turtle", "Animals"],
  ["🍎", "Red apple", "Food", "fruit"],
  ["🍕", "Pizza", "Food", "food"],
  ["☕", "Hot beverage", "Food", "coffee tea"],
  ["🚀", "Rocket", "Travel", "space launch"],
  ["🚗", "Automobile", "Travel", "car"],
  ["✈️", "Airplane", "Travel", "flight travel"],
  ["🏠", "House", "Travel", "home"],
  ["💻", "Laptop", "Objects", "computer technology"],
  ["📱", "Mobile phone", "Objects", "telephone"],
  ["🔒", "Locked", "Objects", "security lock"],
  ["🔑", "Key", "Objects", "password"],
  ["📁", "File folder", "Objects", "directory"],
  ["📄", "Page facing up", "Objects", "document file"],
  ["✅", "Check mark button", "Symbols", "done correct yes"],
  ["☑️", "Check box with check", "Symbols", "done correct"],
  ["❌", "Cross mark", "Symbols", "wrong no cancel"],
  ["⚠️", "Warning", "Symbols", "alert caution"],
  ["❓", "Question mark", "Symbols", "help"],
  ["❗", "Exclamation mark", "Symbols", "important alert"],
  ["➜", "Right arrow", "Symbols", "direction next"],
  ["←", "Left arrow", "Symbols", "direction back"],
  ["↑", "Up arrow", "Symbols", "direction"],
  ["↓", "Down arrow", "Symbols", "direction"],
  ["★", "Black star", "Symbols", "favorite rating"],
  ["☆", "White star", "Symbols", "favorite rating"],
  ["♥", "Heart suit", "Symbols", "love"],
  ["©", "Copyright sign", "Symbols", "legal"],
  ["®", "Registered sign", "Symbols", "legal"],
  ["™", "Trademark sign", "Symbols", "legal"],
  ["∞", "Infinity", "Symbols", "math"],
  ["π", "Pi", "Symbols", "math"],
  ["√", "Square root", "Symbols", "math"],
  ["≠", "Not equal to", "Symbols", "math"],
  ["≤", "Less than or equal to", "Symbols", "math"],
  ["≥", "Greater than or equal to", "Symbols", "math"],
  ["€", "Euro sign", "Symbols", "currency money"],
  ["£", "Pound sign", "Symbols", "currency money"],
  ["¥", "Yen sign", "Symbols", "currency money"],
  ["§", "Section sign", "Symbols", "paragraph legal"],
  ["¶", "Pilcrow sign", "Symbols", "paragraph"],
  ["°", "Degree sign", "Symbols", "temperature"],
  ["→", "Rightwards arrow", "Symbols", "direction next"],
  ["↔", "Left right arrow", "Symbols", "direction"],
  ["•", "Bullet", "Symbols", "list"],
  ["…", "Ellipsis", "Symbols", "punctuation"],
  ["—", "Em dash", "Symbols", "punctuation"],
  ["✓", "Check mark", "Symbols", "done correct yes"],
  ["✗", "Ballot X", "Symbols", "wrong no"]
]

function normalizedUnit(value) {
  return String(value || "").trim().toLowerCase()
}

function unitDefinition(value) {
  const alias = normalizedUnit(value)
  return UNIT_DEFINITIONS.find(unit =>
    unit.aliases.indexOf(alias) >= 0
  ) || null
}

function formatNumber(value) {
  if (value === 0)
    value = 0
  if (value !== 0 && (Math.abs(value) >= 1e15 || Math.abs(value) < 1e-8))
    return value.toExponential(6).replace(/\.?0+e/, "e")
  return String(Number(value.toPrecision(10)))
}

function convertUnits(expression) {
  const numberPattern = "[+-]?(?:\\d+(?:\\.\\d*)?|\\.\\d+)(?:e[+-]?\\d+)?"
  const unitPattern = "[a-z°/]+(?:\\s+[a-z°/]+)*"
  const match = new RegExp(
    "^\\s*(" + numberPattern + ")\\s*(" + unitPattern
      + ")\\s+(?:to|in)\\s+(" + unitPattern + ")\\s*$",
    "i"
  ).exec(String(expression || ""))
  if (!match)
    return null

  const value = Number(match[1])
  const from = unitDefinition(match[2])
  const to = unitDefinition(match[3])
  if (!Number.isFinite(value))
    return { matched: true, valid: false, error: "Enter a finite number to convert." }
  if (!from || !to)
    return { matched: true, valid: false, error: "Unknown conversion unit." }
  if (from.dimension !== to.dimension)
    return { matched: true, valid: false, error: "Those units measure different quantities." }

  let converted
  if (from.dimension === "temperature") {
    const celsius = from.name === "°F"
      ? (value - 32) * 5 / 9
      : from.name === "K" ? value - 273.15 : value
    converted = to.name === "°F"
      ? celsius * 9 / 5 + 32
      : to.name === "K" ? celsius + 273.15 : celsius
  } else {
    converted = value * from.scale / to.scale
  }
  if (!Number.isFinite(converted))
    return { matched: true, valid: false, error: "Conversion does not produce a finite result." }
  return {
    matched: true,
    valid: true,
    value: formatNumber(converted) + " " + to.name,
    text: formatNumber(value) + " " + from.name + " = "
      + formatNumber(converted) + " " + to.name
  }
}

function searchSymbols(query, limit) {
  const terms = String(query || "").trim().toLowerCase().split(/\s+/)
    .filter(Boolean)
  const matches = []
  for (let index = 0; index < SYMBOLS.length; index++) {
    const entry = SYMBOLS[index]
    const searchable = (entry[1] + " " + entry[2] + " emoji symbol "
      + String(entry[3] || "") + " " + entry[0]).toLowerCase()
    if (!terms.every(term => searchable.indexOf(term) >= 0))
      continue
    let score = index / 1000
    const label = entry[1].toLowerCase()
    for (const term of terms) {
      if (label === term)
        score -= 100
      else if (label.startsWith(term))
        score -= 50
      else if (label.indexOf(term) >= 0)
        score -= 20
    }
    matches.push({ entry: entry, score: score, order: index })
  }
  matches.sort((left, right) =>
    left.score === right.score
      ? left.order - right.order : left.score - right.score
  )
  const count = Number.isInteger(limit) ? Math.max(0, limit) : 32
  return matches.slice(0, count).map(match => {
    const entry = match.entry
    return {
      id: "symbol:" + entry[0],
      kind: "symbol",
      provider: "symbols",
      glyph: entry[0],
      label: entry[1],
      description: entry[2] + " · Enter to copy",
      keywords: String(entry[3] || "").split(/\s+/).filter(Boolean),
      value: entry[0]
    }
  })
}

function hashRequest(query) {
  const value = String(query || "").trim()
  const match = /^(md5|sha1|sha256|sha512)(?:\s+|$)([\s\S]*)$/i.exec(value)
  const algorithm = match ? match[1].toLowerCase() : "sha256"
  return {
    algorithm: algorithm,
    command: algorithm + "sum",
    text: match ? match[2] : value
  }
}

const DATE_FORMAT = "+%A, %Y-%m-%d %H:%M:%S %Z (%z)\\nUnix timestamp: %s"
const TIME_ZONE_PATTERN = "[A-Za-z0-9_+-]+(?:/[A-Za-z0-9_+-]+)*"

function validTimeZone(value) {
  return new RegExp("^" + TIME_ZONE_PATTERN + "$").test(String(value || ""))
}

function dateTimeCommand(mode, query) {
  let value = String(query || "").trim()
  if (!value)
    return { valid: false, error: "Enter a date, timestamp, or time zone." }

  if (mode === "time" && validTimeZone(value)) {
    return {
      valid: true,
      command: ["env", "TZ=" + value, "date", DATE_FORMAT],
      description: "Current time in " + value
    }
  }

  if (mode === "time") {
    const conversion = new RegExp(
      "^(.+?)\\s+(" + TIME_ZONE_PATTERN + ")\\s+to\\s+("
        + TIME_ZONE_PATTERN + ")$",
      "i"
    ).exec(value)
    if (conversion) {
      const sourceZone = conversion[2]
      const targetZone = conversion[3]
      const script = "epoch=$(TZ=\"$1\" date --date=\"$2\" +%s) || exit $?; "
        + "TZ=\"$3\" date --date=\"@$epoch\" \"" + DATE_FORMAT + "\""
      return {
        valid: true,
        command: [
          "sh", "-c", script, "myquickshell-time-conversion",
          sourceZone, conversion[1], targetZone
        ],
        description: "Converted from " + sourceZone + " to " + targetZone
      }
    }
  }

  let zone = ""
  const zoneSuffix = new RegExp("\\s+in\\s+(" + TIME_ZONE_PATTERN + ")$", "i")
    .exec(value)
  if (zoneSuffix) {
    zone = zoneSuffix[1]
    value = value.slice(0, zoneSuffix.index).trim()
  }
  if (/^[+-]?\d+(?:\.\d+)?$/.test(value))
    value = "@" + value
  const command = zone ? ["env", "TZ=" + zone, "date"] : ["date"]
  command.push("--date=" + value, DATE_FORMAT)
  return {
    valid: true,
    command: command,
    description: zone ? "Converted in " + zone : "Local date and time"
  }
}

