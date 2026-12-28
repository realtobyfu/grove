import Foundation

/// A bookmark that sends the open page, and the text selected on it, to
/// Grove's capture card. It only opens a `grove://capture` link.
enum BrowserBookmark {
    static let name = "Save to Grove"

    /// `Array.from` counts whole characters, so a cut never splits an emoji;
    /// one more than Grove keeps is sent, so Grove can tell it was cut.
    /// `encodeURIComponent` throws on half a surrogate pair, so those go first.
    static let script = #"(()=>{let s='';try{s=String(getSelection()||'')}catch(e){}"#
        + "s=Array.from(s.trim()).slice(0,\(CaptureLink.maxPassageLength + 1)).join('')"
        + #".replace(/[\uD800-\uDFFF]/gu,'');"#
        + "location.href='grove://capture?url='+encodeURIComponent(location.href)"
        + "+(s?'&text='+encodeURIComponent(s):'')})()"

    /// The bookmark's address. Percent-encoded, which browsers undo before
    /// running it, so it survives being dragged or pasted as a URL.
    static let address = "javascript:"
        + (script.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? script)
}
