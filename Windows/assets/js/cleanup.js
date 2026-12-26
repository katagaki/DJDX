function waitForElementToExist(selector) {
    return new Promise(resolve => {
        if (document.querySelector(selector)) {
            return resolve(document.querySelector(selector))
        }
        const observer = new MutationObserver(mutations => {
            if (document.querySelector(selector)) {
                observer.disconnect()
                resolve(document.querySelector(selector))
            }
        })
        observer.observe(document.body, {
            childList: true,
            subtree: true
        })
    })
}

var head = document.head || document.getElementsByTagName('head')[0]
var style = document.createElement('style')
style.type = 'text/css'

var disableSelectionCSS = '*{-webkit-touch-callout:none;-webkit-user-select:none}'
style.appendChild(document.createTextNode(disableSelectionCSS))
head.appendChild(style)

document.body.style.setProperty('margin-bottom', '0', 'important')

for (const selector of [
    '#id_nav_menu_1', '#menu-sp', '#menu-pc', '#log-on', '#page-title',
    'footer', '#synalio-iframe', '#onetrust-consent-sdk', '#page-top', '.fs-6'
]) {
    waitForElementToExist(selector).then(() => document.querySelector(selector).remove())
}
