class_name Fa
extends RefCounted
## Persian text helpers for the UI: Persian digits and number formats.
## Use digits() for plain numbers, num() for grouped whole numbers and
## fmt() for any number text that still has Latin digits and separators.


static func digits(text: String) -> String:
	var result := text
	for i in 10:
		result = result.replace(str(i), "۰۱۲۳۴۵۶۷۸۹"[i])
	return result


## Persian digits, decimal point and thousands separator.
static func fmt(text: String) -> String:
	return digits(text).replace(",", "٬").replace(".", "٫")


## Whole number with Persian digits and thousands separator: 12500 -> ۱۲٬۵۰۰.
static func num(value: int) -> String:
	var sign_text := "−" if value < 0 else ""
	var digits_text := str(absi(value))
	var out := ""
	while digits_text.length() > 3:
		out = "٬" + digits_text.substr(digits_text.length() - 3) + out
		digits_text = digits_text.substr(0, digits_text.length() - 3)
	return sign_text + digits(digits_text + out)


## Decimal number with Persian digits: dec(87.5) -> ۸۷٫۵.
static func dec(value: float, decimals: int = 1) -> String:
	return fmt(("%." + str(decimals) + "f") % value)
