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
            </div>
        </footer>
    `
}
