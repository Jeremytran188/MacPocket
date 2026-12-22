import { createPrivateKey, createPublicKey, generateKeyPairSync } from 'node:crypto'
import { readFileSync, writeFileSync, existsSync } from 'node:fs'
import { homedir } from 'node:os'
import { join } from 'node:path'
import assert from 'node:assert/strict'

const publicFile = 'SparklePublicKey.txt'
const privateFile = join(homedir(), '.macpocket-sparkle-key')
const encode = value => Buffer.from(value, 'base64url').toString('base64')

if (process.argv[2] === '--verify') {
  const seed = Buffer.from(process.env.SPARKLE_PRIVATE_KEY.trim(), 'base64')
  assert(seed.length === 32, 'Expected a 32-byte Sparkle seed')
  // RFC 8410 PKCS#8 prefix for an Ed25519 seed.
  const key = createPrivateKey({
    format: 'der', type: 'pkcs8',
    key: Buffer.concat([Buffer.from('302e020100300506032b657004220420', 'hex'), seed])
  })
  const actual = createPublicKey(key).export({ format: 'jwk' })
  assert.equal(encode(actual.x), readFileSync(publicFile, 'utf8').trim(), 'Wrong signing key')
} else {
  assert(!existsSync(publicFile), 'Public key already exists. Keep the existing signing key.')
  const { privateKey } = generateKeyPairSync('ed25519')
  const { x, d } = privateKey.export({ format: 'jwk' })
  writeFileSync(privateFile, encode(d), { flag: 'wx', mode: 0o600 })
  writeFileSync(publicFile, encode(x) + '\n', { flag: 'wx' })
  console.log('Back up the private key securely:', privateFile)
  console.log('Commit only SparklePublicKey.txt')
}
