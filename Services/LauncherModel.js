.pragma library

function parseJsonc(source) {
  const text = String(source || "")
  let output = ""
  let inString = false
  let escaped = false
  for (let index = 0; index < text.length; index++) {
    const character = text[index]
    const next = text[index + 1]
    if (inString) {
      output += character
      if (escaped)
        escaped = false
      else if (character === "\\")
        escaped = true
      else if (character === "\"")
        inString = false
      continue
    }
    if (character === "\"") {
      inString = true
      output += character
    } else if (character === "/" && next === "/") {
      while (index < text.length && text[index] !== "\n")
        index++
      output += "\n"
    } else if (character === "/" && next === "*") {
      index += 2
      while (index + 1 < text.length
          && !(text[index] === "*" && text[index + 1] === "/"))
        index++
      index++
    } else if (character === ",") {
      let lookahead = index + 1
      while (lookahead < text.length && /\s/.test(text[lookahead]))
        lookahead++
      if (text[lookahead] !== "}" && text[lookahead] !== "]")
        output += character
    } else {
      output += character
    }
  }
  return JSON.parse(output)
}

function queryMode(query) {
  const value = String(query || "").trim()
  const utilityMode = /^(date|time)(?:\s*:?\s+|:|$)/i.exec(value)
  if (utilityMode) {
    const mode = utilityMode[1].toLowerCase()
    return {
      mode: mode,
      query: value.slice(utilityMode[0].length).trim()
    }
  }
  const prefixes = {
    ">": "command",
    "=": "calculator",
    "@": "web",
    "/": "files",
    "?": "settings",
    "#": "hash",
    ":": "symbols"
  }
  const prefix = value.charAt(0)
  return prefixes[prefix]
    ? { mode: prefixes[prefix], query: value.slice(1).trim() }
    : { mode: "all", query: value }
}

function appendTextParts(parts, value) {
  if (Array.isArray(value)) {
    for (const item of value)
      appendTextParts(parts, item)
  } else if (value !== undefined && value !== null) {
    parts.push(String(value))
  }
}

function resultText(item) {
  const parts = []
  appendTextParts(parts, item.label)
  appendTextParts(parts, item.id)
  appendTextParts(parts, item.description)
  appendTextParts(parts, item.keywords)
  appendTextParts(parts, item.aliases)
  return parts.join(" ").toLowerCase()
}

function score(item, query, originalIndex) {
  const terms = String(query || "").toLowerCase().trim().split(/\s+/)
    .filter(Boolean)
  if (terms.length === 0)
    return Number(item.baseScore || 0) + originalIndex / 1000

  const label = String(item.label || "").toLowerCase()
  const text = resultText(item)
  let score = Number(item.baseScore || 0)
  for (const term of terms) {
    const index = text.indexOf(term)
    if (index < 0)
      return Infinity
    if (label === term)
      score -= 100
    else if (label.startsWith(term))
      score -= 60
    else if (new RegExp("(^|\\s)" + escapeRegExp(term)).test(label))
      score -= 35
    else if (label.indexOf(term) >= 0)
      score -= 20
    else if (Array.isArray(item.keywords)
        && item.keywords.join(" ").toLowerCase().indexOf(term) >= 0)
      score -= 12
    else
      score -= 5
  }
  return score + originalIndex / 1000
}

function escapeRegExp(value) {
  return String(value).replace(/[.*+?^${}()|[\]\\]/g, "\\$&")
}

function search(items, query, limit) {
  const routed = queryMode(query)
  const source = Array.isArray(items) ? items : []
  const matches = []
  for (let index = 0; index < source.length; index++) {
    const item = source[index]
    if (!item || (routed.mode !== "all" && item.provider !== routed.mode))
      continue
    if (item.disabled)
      continue
    const itemScore = score(item, routed.query, index)
    if (Number.isFinite(itemScore))
      matches.push({ item: item, score: itemScore, order: index })
  }
  matches.sort((left, right) =>
    left.score === right.score
      ? left.order - right.order : left.score - right.score
  )
  const count = Number.isInteger(limit) ? Math.max(0, limit) : 10
  return {
    mode: routed.mode,
    query: routed.query,
    results: matches.slice(0, count).map(match => match.item)
  }
}

function searchApplications(items, query, limit) {
  const applications = Array.isArray(items) ? items : []
  const candidates = applications.map(application => Object.assign(
    {}, application, { keywords: Array.from(application.keywords || []) }
  ))
  const actionItems = []
  for (const application of applications) {
    const actions = Array.isArray(application.desktopActions)
      ? application.desktopActions : []
    for (const action of actions)
      actionItems.push(action)
  }
  const actionMatches = String(query || "").trim()
    ? search(actionItems, query, actionItems.length).results : []

  for (const action of actionMatches) {
    const application = candidates.find(item => item.appId === action.appId)
    if (!application)
      continue
    for (const keyword of [action.label, action.description]) {
      if (keyword && application.keywords.indexOf(keyword) < 0)
        application.keywords.push(keyword)
    }
    application.baseScore = Math.min(
      Number(application.baseScore || 0),
      Number(action.baseScore || 0) - 1
    )
  }

  return search(candidates, query, limit)
}

function calculate(expression) {
  const tokens = []
  const source = String(expression || "")
  const numberPattern = /^(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?/
  let index = 0
  while (index < source.length) {
    if (/\s/.test(source[index])) {
      index++
      continue
    }
    const number = numberPattern.exec(source.slice(index))
    if (number) {
      tokens.push({ type: "number", value: Number(number[0]) })
      index += number[0].length
      continue
    }
    const identifier = /^[A-Za-z_][A-Za-z0-9_]*/.exec(source.slice(index))
    if (identifier) {
      tokens.push({ type: "identifier", value: identifier[0].toLowerCase() })
      index += identifier[0].length
      continue
    }
    if ("+-*/%^(),".indexOf(source[index]) >= 0) {
      tokens.push({ type: "operator", value: source[index++] })
      continue
    }
    return { valid: false, error: "Unsupported character in expression." }
  }
  if (tokens.length === 0)
    return { valid: false, error: "Enter a calculation after =." }

  let cursor = 0
  const peek = value => tokens[cursor]?.value === value
  const consume = value => {
    if (value && !peek(value))
      throw new Error("Expected " + value + ".")
    return tokens[cursor++]
  }
  let parseAdditive
  const parsePrimary = () => {
    if (peek("+")) {
      consume("+")
      return parsePrimary()
    }
    if (peek("-")) {
      consume("-")
      return -parsePrimary()
    }
    const token = consume()
    if (!token)
      throw new Error("Expression is incomplete.")
    if (token.type === "number")
      return token.value
    if (token.value === "(") {
      const value = parseAdditive()
      consume(")")
      return value
    }
    if (token.type !== "identifier")
      throw new Error("Expected a number or function.")
    if (token.value === "pi")
      return Math.PI
    if (token.value === "e")
      return Math.E
    consume("(")
    const args = [parseAdditive()]
    while (peek(",")) {
      consume(",")
      args.push(parseAdditive())
    }
    consume(")")
    const functions = {
      abs: Math.abs, ceil: Math.ceil, cos: Math.cos, exp: Math.exp,
      floor: Math.floor, log: Math.log, log10: Math.log10,
      max: Math.max, min: Math.min, pow: Math.pow, round: Math.round,
      sin: Math.sin, sqrt: Math.sqrt, tan: Math.tan
    }
    const fn = functions[token.value]
    if (!fn)
      throw new Error("Unknown function: " + token.value)
    return fn.apply(Math, args)
  }
  const parsePower = () => {
    const base = parsePrimary()
    if (!peek("^"))
      return base
    consume("^")
    return Math.pow(base, parsePower())
  }
  const parseMultiplicative = () => {
    let value = parsePower()
    while (peek("*") || peek("/") || peek("%")) {
      const operator = consume().value
      const right = parsePower()
      if (operator === "*")
        value *= right
      else if (operator === "/")
        value /= right
      else
        value %= right
    }
    return value
  }
  parseAdditive = () => {
    let value = parseMultiplicative()
    while (peek("+") || peek("-")) {
      const operator = consume().value
      const right = parseMultiplicative()
      value = operator === "+" ? value + right : value - right
    }
    return value
  }

  try {
    const value = parseAdditive()
    if (cursor !== tokens.length)
      throw new Error("Unexpected input after calculation.")
    if (!Number.isFinite(value))
      throw new Error("Calculation does not produce a finite result.")
    return { valid: true, value: value, text: String(Number(value.toPrecision(12))) }
  } catch (error) {
    return { valid: false, error: error.message }
  }
}
