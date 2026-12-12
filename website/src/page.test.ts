// @vitest-environment happy-dom
import { beforeAll, describe, expect, it } from 'vite-plus/test'
import { renderNotFoundPage, renderPage } from './page.ts'
import { copyCommand, ids, installCommand, links } from './site.ts'

function parsePage(render: () => string = renderPage): Document {
    return new DOMParser().parseFromString(render(), 'text/html')
}

describe('renderPage', () => {
    let page: Document

    beforeAll(() => {
        page = parsePage()
    })

    it('renders one top bar, main landmark and footer', () => {
        expect(page.querySelectorAll('body > header.topbar')).toHaveLength(1)
        expect(page.querySelectorAll('body > main#top')).toHaveLength(1)
        expect(page.querySelectorAll('body > footer.footer')).toHaveLength(1)
    })

    it('loads the footer badges with the page, so they are there before anyone scrolls down', () => {
        const badges = [...page.querySelectorAll('footer .footer-badges img')]

        expect(badges.length).toBeGreaterThan(0)
        for (const badge of badges) {
            expect(badge.getAttribute('loading')).toBeNull()
        }
    })

    it('has a single top-level heading', () => {
        const headings = page.querySelectorAll('h1')

        expect(headings).toHaveLength(1)
        expect(headings[0].textContent).toContain('A black menu bar')
        expect(headings[0].querySelector('.accent')?.textContent).toBe('macOS')
    })

    it('renders every section in order', () => {
        const sections = [...page.querySelectorAll('main > section')].map(
            (section) => section.className,
        )

        expect(sections).toEqual(['hero', 'points', 'how', 'menu-section', 'install'])
    })

    it('renders every element the browser scripts look up', () => {
        for (const id of Object.values(ids)) {
            expect(page.querySelectorAll(`#${id}`), `#${id}`).toHaveLength(1)
        }
    })

    it('gives every in-page link a target', () => {
        for (const link of page.querySelectorAll('a[href^="#"]')) {
            const id = link.getAttribute('href')?.slice(1)
            expect(page.getElementById(id ?? ''), `#${id}`).not.toBeNull()
        }
    })

    it('shows the install command next to every copy button', () => {
        const buttons = [...page.querySelectorAll(`button[command="${copyCommand}"]`)]

        expect(buttons.length).toBeGreaterThan(0)
        for (const button of buttons) {
            const target = page.getElementById(button.getAttribute('commandfor') ?? '')
            expect(target?.textContent).toBe(installCommand)
        }
    })

    it('gives every copy button a status region that screen readers announce', () => {
        for (const button of page.querySelectorAll(`button[command="${copyCommand}"]`)) {
            expect(button.textContent?.replace(/\s+/g, ' ').trim()).toBe('Copy install command')
            expect(button.parentElement?.querySelector('.copy-status')?.getAttribute('role')).toBe(
                'status',
            )
        }
    })

    it('offers the disk image next to every install command', () => {
        const downloads = [...page.querySelectorAll('a.button.primary')]

        expect(downloads.map((link) => link.getAttribute('href'))).toEqual([
            links.download,
            links.download,
        ])
        for (const link of downloads) {
            expect(link.parentElement?.querySelector('.command code')?.textContent).toBe(
                installCommand,
            )
        }
    })

    it('starts the demo with Nightbar off and Launch at Login on', () => {
        const desktop = page.getElementById(ids.desktop)
        const menuItems = [...page.querySelectorAll('.status-menu > li:not(.sep)')]

        expect(desktop?.dataset.nightbar).toBe('off')
        expect(menuItems.map((item) => item.classList.contains('checked'))).toEqual([
            false,
            false,
            true,
            false,
            false,
            false,
        ])
    })

    // Safari drops list semantics from lists styled with list-style: none, unless they say role="list".
    it('keeps the role of lists the page shows without bullets', () => {
        for (const list of page.querySelectorAll('.how-steps, .steps, .facts')) {
            expect(list.getAttribute('role'), list.className).toBe('list')
        }
    })

    it('hides decorative icons from screen readers', () => {
        const icons = [...page.querySelectorAll('svg')]

        expect(icons.length).toBeGreaterThan(0)
        for (const icon of icons) {
            expect(icon.getAttribute('aria-hidden')).toBe('true')
        }
    })
})

describe('renderNotFoundPage', () => {
    let page: Document
    let landingPage: Document

    beforeAll(() => {
        page = parsePage(renderNotFoundPage)
        landingPage = parsePage()
    })

    it('renders one top bar, main landmark and footer around a single heading', () => {
        expect(page.querySelectorAll('body > header.topbar')).toHaveLength(1)
        expect(page.querySelectorAll('body > main#top > section.not-found')).toHaveLength(1)
        expect(page.querySelectorAll('body > footer.footer')).toHaveLength(1)
        expect(page.querySelectorAll('h1')).toHaveLength(1)
        expect(page.querySelector('h1')?.textContent).toBe('This page is dark')
    })

    it('links back to the landing page', () => {
        expect(page.querySelector('main a[href="/"]')?.textContent).toContain('Back to Nightbar')
    })

    // The page is served on any unknown path, so a bare #how would point at the 404 page itself.
    it('points its section links at parts the landing page has', () => {
        const sectionLinks = [...page.querySelectorAll('a[href^="/#"]')]

        expect(sectionLinks.length).toBeGreaterThan(0)
        for (const link of sectionLinks) {
            const id = link.getAttribute('href')?.slice(2)
            expect(landingPage.getElementById(id ?? ''), `/#${id}`).not.toBeNull()
        }
    })

    it('has no link to a part of itself other than the skip link', () => {
        const fragmentLinks = [...page.querySelectorAll('a[href^="#"]')]

        expect(fragmentLinks.map((link) => link.className)).toEqual(['skip-link'])
    })
})
