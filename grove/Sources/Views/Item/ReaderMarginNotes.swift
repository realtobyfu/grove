import Foundation

/// The user's own notes inside the reader page: beside the paragraph when the
/// window has room, behind a small mark at the paragraph when it has not.
///
/// Every note lives in a shadow root, so the page's text stays exactly the
/// article's: highlights, find and scroll-to-text walk `document.body` and
/// never enter one, and a selection across a note does not pick it up.
extension ReaderTemplate {
    /// The text of each paragraph, by position. Paragraphs in captions, tables
    /// and embedded parts are sent empty, so the positions still hold.
    static let paragraphsJS = "window.__groveParagraphs ? window.__groveParagraphs() : [];"

    /// Shows `notes` and drops the ones before them. An empty list clears.
    /// The user's text travels as JSON and becomes text nodes only.
    static func placeNotesJS(_ notes: [MarginNotes.Placement]) -> String {
        let list: [[String: Any]] = notes.map {
            [
                "paragraph": $0.paragraph,
                "id": $0.note.itemID.uuidString,
                "text": $0.note.text,
                "title": $0.note.title,
            ]
        }
        guard let data = try? JSONSerialization.data(withJSONObject: list),
              let json = String(data: data, encoding: .utf8) else { return "" }
        return "window.__grovePlaceNotes && window.__grovePlaceNotes(\(json));"
    }

    static let marginNotesJS = """
    (function() {
        var MIN_WIDTH = 180;
        var MAX_WIDTH = 240;
        var GAP = 32;
        var EDGE = 20;
        var layer = null;
        var placed = [];

        var STYLE = `
            :host { display: block; -webkit-user-select: none; user-select: none; }
            :host([hidden]) { display: none; }
            :host(.beside), :host(.mark) { position: absolute; }
            :host(.below) { margin: 0 0 1.1em; }
            * { box-sizing: border-box; }
            button {
                display: block; width: 100%; margin: 0; padding: 0; border: 0;
                background: none; color: var(--fg); text-align: left; cursor: pointer;
                font: 400 14px/1.45 \(sansStack);
                font-style: normal;
                -webkit-tap-highlight-color: transparent;
                animation: appear 400ms ease-out;
            }
            button:focus-visible { outline: 2px solid var(--fg-secondary); outline-offset: 4px; border-radius: 2px; }
            .words {
                display: -webkit-box; -webkit-box-orient: vertical; -webkit-line-clamp: 7;
                overflow: hidden; white-space: pre-line; overflow-wrap: anywhere;
            }
            .source {
                display: block; margin-top: 6px; color: var(--fg-secondary);
                font: 400 12px/1.4 \(monoStack); overflow-wrap: anywhere;
            }
            button:hover .source { color: var(--fg); }
            :host(.below) button {
                min-height: 44px; padding: 2px 0 2px 14px; border-left: 2px solid var(--border);
                font-size: 16px;
            }
            :host(.below) .words { -webkit-line-clamp: 14; }
            .toggle {
                display: flex; align-items: center; justify-content: flex-end;
                height: 100%; padding-right: 5px; color: var(--fg-secondary);
            }
            .toggle:hover, .toggle[aria-expanded="true"] { color: var(--fg); }
            .toggle svg { width: 13px; height: 13px; }
            @keyframes appear { from { opacity: 0; } to { opacity: 1; } }
            @media (prefers-reduced-motion: reduce) { button { animation: none; } }
        `;

        var ICON = '<svg viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.4" '
            + 'stroke-linejoin="round" aria-hidden="true"><path d="M2 2.7h12v8.6H7.2L4 14v-2.7H2z"></path></svg>';

        function paragraphs() { return document.querySelectorAll('.grove-content p'); }

        function isBodyText(element) {
            for (var p = element.parentElement; p; p = p.parentElement) {
                if (/^(FIGURE|FIGCAPTION|TABLE|ASIDE|DETAILS|PRE)$/.test(p.tagName)) { return false; }
            }
            return true;
        }

        window.__groveParagraphs = function() {
            var list = paragraphs();
            var texts = [];
            for (var i = 0; i < list.length; i++) {
                texts.push(isBodyText(list[i]) ? list[i].textContent.trim() : '');
            }
            return texts;
        };

        // An element whose content is out of reach of everything that reads
        // or marks the article.
        function sealed(className, content) {
            var host = document.createElement('div');
            host.className = className;
            var root = host.attachShadow({ mode: 'open' });
            var style = document.createElement('style');
            style.textContent = STYLE;
            root.appendChild(style);
            root.appendChild(content);
            return host;
        }

        function line(className, text) {
            var span = document.createElement('span');
            span.className = className;
            span.textContent = text;
            return span;
        }

        function makeNote(entry) {
            var button = document.createElement('button');
            button.setAttribute('type', 'button');
            button.appendChild(line('words', entry.text));
            button.appendChild(line('source', entry.title ? 'Your note \\u00b7 ' + entry.title : 'Your note'));
            button.addEventListener('click', function() {
                try { window.webkit.messageHandlers.openNote.postMessage(entry.id); } catch (e) { /* no app */ }
            });
            return sealed('beside', button);
        }

        function makeMark(entry) {
            var button = document.createElement('button');
            button.setAttribute('type', 'button');
            button.setAttribute('aria-label', 'Your note');
            button.setAttribute('aria-expanded', 'false');
            button.className = 'toggle';
            button.innerHTML = ICON;
            button.addEventListener('click', function() {
                entry.isOpen = !entry.isOpen;
                button.setAttribute('aria-expanded', entry.isOpen ? 'true' : 'false');
                layout();
            });
            return sealed('mark', button);
        }

        // Moves `node` only when it is somewhere else, so a repeated pass
        // changes nothing and the resize observer comes to rest.
        function putAfter(node, reference) {
            if (reference.nextSibling !== node) { reference.parentNode.insertBefore(node, reference.nextSibling); }
        }

        function putInLayer(node) {
            if (node.parentNode !== layer) { layer.appendChild(node); }
        }

        function layout() {
            var content = document.querySelector('.grove-content');
            if (!content || !layer) { return; }
            var width = document.documentElement.clientWidth;
            var textEdge = content.getBoundingClientRect().right;
            var room = width - textEdge - GAP - EDGE;
            var isWide = room >= MIN_WIDTH;
            var i, entry;

            // The open notes first: they change where the marks go.
            for (i = 0; i < placed.length; i++) {
                entry = placed[i];
                entry.note.hidden = !isWide && !entry.isOpen;
                entry.mark.hidden = isWide;
                entry.note.className = isWide ? 'beside' : 'below';
                if (isWide) {
                    putInLayer(entry.note);
                } else {
                    entry.note.style.cssText = '';
                    putAfter(entry.note, entry.paragraph);
                }
            }

            var free = 0;
            for (i = 0; i < placed.length; i++) {
                entry = placed[i];
                var box = entry.paragraph.getBoundingClientRect();
                if (isWide) {
                    // Down a little, so that the first lines of the two sizes meet.
                    var top = Math.max(box.top + window.scrollY + 6, free);
                    entry.note.style.cssText = 'left:' + (textEdge + GAP) + 'px;top:' + top
                        + 'px;width:' + Math.min(room, MAX_WIDTH) + 'px';
                    free = top + entry.note.getBoundingClientRect().height + 24;
                } else {
                    // Beside the last line, because the note opens below it.
                    var lineHeight = parseFloat(window.getComputedStyle(entry.paragraph).lineHeight) || 28;
                    var isTouch = window.matchMedia('(pointer: coarse)').matches;
                    var high = isTouch ? 44 : 28;
                    var wide = isTouch ? 44 : 24;
                    entry.mark.style.cssText = 'left:' + (width - wide) + 'px;top:'
                        + (box.bottom + window.scrollY - lineHeight / 2 - high / 2)
                        + 'px;width:' + wide + 'px;height:' + high + 'px';
                }
            }
        }

        function clear() {
            for (var i = 0; i < placed.length; i++) { placed[i].note.remove(); }
            placed = [];
            if (layer) { layer.remove(); }
            layer = null;
        }

        window.__grovePlaceNotes = function(list) {
            clear();
            if (!list || !list.length) { return 0; }
            var all = paragraphs();
            layer = document.createElement('div');
            layer.className = 'grove-notes';
            layer.style.cssText = 'position:absolute;top:0;left:0;width:0;height:0';
            document.body.appendChild(layer);
            for (var i = 0; i < list.length; i++) {
                var paragraph = all[list[i].paragraph];
                if (!paragraph) { continue; }
                var entry = { paragraph: paragraph, id: list[i].id, text: list[i].text, title: list[i].title, isOpen: false };
                entry.mark = makeMark(entry);
                entry.note = makeNote(entry);
                layer.appendChild(entry.mark);
                placed.push(entry);
            }
            layout();
            return placed.length;
        };

        // Late pictures, another text size or a resized window all move the text.
        window.addEventListener('resize', layout);
        window.addEventListener('load', layout);
        if (typeof ResizeObserver !== 'undefined') {
            var content = document.querySelector('.grove-content');
            if (content) { new ResizeObserver(layout).observe(content); }
        }
    })();
    """
}
