import assert from 'node:assert/strict'
import { spawnSync } from 'node:child_process'
import * as baseline from 'viem-246'
import * as middle from 'viem-255'
import * as latest from 'viem-258'

const cases = []
const add = (op, text, size) => cases.push({ op, text, size })

function reference(v, { op, text, size }) {
  try {
    switch (op) {
      case 'strict': return String(v.isHex(text))
      case 'loose': return String(v.isHex(text, { strict: false }))
      case 'decode': return Buffer.from(v.hexToBytes(text)).toString('hex')
      case 'integer': return String(v.hexToBigInt(text))
      case 'number': return v.numberToHex(BigInt(text), { size })
      case 'bytes': return v.bytesToHex(Buffer.from(text, 'utf8'), { size })
      case 'left': case 'right': return v.padHex(text, { size, dir: op })
      default: throw new Error('unknown operation')
    }
  } catch (err) {
    if (['SizeExceedsPaddingSizeError', 'SizeOverflowError', 'IntegerOutOfRangeError'].includes(err.name)) {
      return 'too-small'
    }
    throw err
  }
}

for (const text of ['', '0', '0xg', '0x12z', 'abc', '0Xf', '0x00+1', '0x1_2', '0xé', '0x\n']) {
  add('strict', text)
  add('loose', text)
}

for (let digits = 0; digits <= 80; digits++) {
  const text = '0x' + '0aB9fE76'.repeat(10).slice(0, digits)
  add('strict', text)
  add('loose', text)
  add('decode', text)
  if (digits > 0 && digits <= 64) add('integer', text)
  for (const size of [0, 1, Math.ceil(digits / 2), 32, 64]) {
    add('left', text, size)
    add('right', text, size)
  }
}

for (let bit = 0n; bit < 256n; bit++) {
  const power = 1n << bit
  for (const value of [power - 1n, power, power + 1n]) {
    add('integer', '0x' + value.toString(16))
    for (const size of [undefined, 0, 1, 2, 8, 16, 20, 31, 32, 33]) {
      add('number', value.toString(), size)
    }
  }
}
add('number', ((1n << 256n) - 1n).toString(), 32)
for (const text of ['', '\0', 'ABC', '💡', 'a\0b', 'x'.repeat(33)]) {
  for (const size of [undefined, 0, 1, 2, 3, 4, 32, 33]) add('bytes', text, size)
}

const batch = spawnSync(process.argv[2], [], { input: JSON.stringify(cases), encoding: 'utf8', maxBuffer: 8 << 20 })
assert.equal(batch.status, 0, batch.error?.message ?? batch.stderr)
const output = JSON.parse(batch.stdout)
assert.equal(output.length, cases.length)
for (const [version, v] of [['2.46.0', baseline], ['2.55.2', middle], ['2.58.14', latest]]) {
  cases.forEach((query, index) => {
    const expected = reference(v, query)
    assert.equal(output[index], expected, version + ' ' + JSON.stringify(query) + ' expected ' + expected + ' got ' + output[index])
  })
  console.log('Matched ' + cases.length + ' cases against viem ' + version)
}
