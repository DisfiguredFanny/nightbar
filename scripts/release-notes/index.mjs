// Prints the release notes for <tag>, written from the Conventional Commits since <previous tag>
// with the same plugin and preset semantic-release uses: features, bug fixes and performance
// improvements, each linked to its commit and to the issues it closes. Other types (docs, ci,
// build, chore, refactor, test) are left out.
//
// Usage: node scripts/release-notes/index.mjs <tag> [<previous tag>]
//
// Without a previous tag the notes cover every commit up to <tag>. The header shows the date
// <tag>'s commit was made, so notes written later for an old release keep that release's date.
import { execFileSync } from 'node:child_process'
import { generateNotes } from '@semantic-release/release-notes-generator'

const [tag, previousTag] = process.argv.slice(2)
if (!tag) {
    console.error('Usage: node scripts/release-notes/index.mjs <tag> [<previous tag>]')
    process.exit(1)
}

const git = (...args) => execFileSync('git', args, { encoding: 'utf8' })

const commitsBetween = (from, to) =>
    git('log', '--format=%H%x00%B%x1e', from ? `${from}..${to}` : to)
        .split('\x1e')
        .map((entry) => entry.trim())
        .filter(Boolean)
        .map((entry) => {
            const [hash, message] = entry.split('\x00')
            return { hash, message }
        })

const repositoryUrl = git('remote', 'get-url', 'origin')
    .trim()
    .replace(/^git@github\.com:/, 'https://github.com/')
const releaseDate = git('log', '-1', '--format=%cs', tag).trim()

const notes = await generateNotes(
    {
        preset: 'conventionalcommits',
        writerOpts: { finalizeContext: (context) => ({ ...context, date: releaseDate }) },
    },
    {
        commits: commitsBetween(previousTag, tag),
        lastRelease: { gitTag: previousTag },
        nextRelease: { gitTag: tag, version: tag.replace(/^v/, '') },
        options: { repositoryUrl },
        cwd: process.cwd(),
    },
)
process.stdout.write(`${notes.trim()}\n`)
