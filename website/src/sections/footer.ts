import { icon } from '../icons.ts'
import { links, type LandingPagePath } from '../site.ts'

interface LinkGroup {
    title: string
    links: { label: string; href: string }[]
}

const projectGroup: LinkGroup = {
    title: 'Project',
    links: [
        { label: 'GitHub', href: links.repository },
        { label: 'Releases', href: links.releases },
        { label: 'Install script', href: links.installScriptSource },
    ],
}

function landingPageGroup(landingPage: LandingPagePath): LinkGroup {
    return {
        title: landingPage === '' ? 'On this page' : 'Nightbar',
        links: [
            { label: 'How it works', href: `${landingPage}#how` },
            { label: 'Install', href: `${landingPage}#install` },
        ],
    }
}

function renderGroup({ title, links: groupLinks }: LinkGroup): string {
    return /* HTML */ `
        <nav class="footer-group" aria-label="${title}">
            <p class="label">${title}</p>
            ${groupLinks.map(({ label, href }) => `<a href="${href}">${label}</a>`).join('')}
        </nav>
    `
}

/** A badge an app directory asks featured apps to show, linking back to Nightbar's listing. */
interface Badge {
    href: string
    image: string
    alt: string
    width: number
    height: number
}

const badges: Badge[] = [
    {
        href: 'https://twelve.tools',
        image: 'https://twelve.tools/badge1-dark.svg',
        alt: 'Featured on Twelve Tools',
        width: 148,
        height: 40,
    },
    {
        href: 'https://findly.tools/nightbar?utm_source=nightbar',
        image: 'https://findly.tools/badges/findly-tools-badge-dark.svg',
        alt: 'Featured on Findly.tools',
        width: 126,
        height: 40,
    },
    {
        href: 'https://macbase.app/apps/nightbar?ref=badge',
        image: 'https://macbase.app/badge/featured-on-macbase-dark.svg',
        alt: 'Nightbar is featured on MacBase',
        // A laurel with no box around it, so it needs more height than the others to read as big.
        width: 150,
        height: 48,
    },
]

/** Loaded with the page, not lazily, so the badges are already there when someone scrolls down. */
function renderBadge({ href, image, alt, width, height }: Badge): string {
    return /* HTML */ `
        <a href="${href}" target="_blank" rel="noopener">
            <img src="${image}" alt="${alt}" width="${width}" height="${height}" />
        </a>
    `
}

export function renderFooter(landingPage: LandingPagePath): string {
    return /* HTML */ `
        <footer class="footer rail">
            <div class="footer-top">
                <div class="footer-brand">
                    ${icon('mark', { className: 'brand-mark' })}
                    <p>A black menu bar for macOS.<br />Free, with public source code.</p>
                </div>
                ${[projectGroup, landingPageGroup(landingPage)].map(renderGroup).join('')}
            </div>
            <div class="footer-base">
                <p class="label">Nightbar · for macOS 14 and later</p>
                <div class="footer-badges">${badges.map(renderBadge).join('')}</div>
            </div>
        </footer>
    `
}
