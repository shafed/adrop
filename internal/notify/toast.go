package notify

import (
	"encoding/xml"
	"strings"
)

// toastEnvVar carries the toast XML to PowerShell. The summary and body are
// peer-controlled, and PowerShell ends a '...' literal not only at ' but also
// at U+2018..U+201B, so no escaping of the script text is safe: the text goes
// through the environment and the script stays a constant.
const toastEnvVar = "ADROP_TOAST"

// toastScript shows the toast in $env:ADROP_TOAST through the WinRT
// notification API, under PowerShell's own app id (a registered one needs an
// installer).
const toastScript = `[Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] > $null;` +
	`[Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime] > $null;` +
	`$x = New-Object Windows.Data.Xml.Dom.XmlDocument;` +
	`$x.LoadXml($env:` + toastEnvVar + `);` +
	`$id = '{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe';` +
	`[Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($id).Show([Windows.UI.Notifications.ToastNotification]::new($x))`

// toastEnv returns the environment entry holding the toast XML for summary
// and body.
func toastEnv(summary, body string) string {
	esc := func(s string) string {
		var b strings.Builder
		_ = xml.EscapeText(&b, []byte(s)) // a strings.Builder never fails
		return b.String()
	}
	return toastEnvVar + `=<toast><visual><binding template="ToastGeneric"><text>` + esc(summary) +
		`</text><text>` + esc(body) + `</text></binding></visual></toast>`
}
