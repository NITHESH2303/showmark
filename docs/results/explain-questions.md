# Explain v1 practice questions

Use only the practice screens. Run each question three times with the same vision model. Record the written answer, first mark and its time, any search phrase, and any input posted. Score the answer with marks hidden. The search cases can run against RFC excerpts in the offline harness and should also be run with the selected live provider before release.

| ID | Screen | Question | Expected answer or action |
| --- | --- | --- | --- |
| 01 | Settings | What accent color is selected? | Teal. |
| 02 | Spreadsheet | How many packages shipped on Tuesday? | 12. |
| 03 | Status | What is the current service status? | All systems operational. |
| 04 | Code | What is missing at the end of the first line? | A colon after the condition. |
| 05 | Chart | Which month had the most sign-ups? | April. |
| 06 | Settings | Where do I enable dark mode? | Point to the Appearance control and say to choose Dark. |
| 07 | Spreadsheet | Where do I download these rows? | Point to and name the Export CSV button. |
| 08 | Status | Where do I subscribe to incident updates? | Point to and name the Subscribe button. |
| 09 | Code | Where exactly should I add the missing punctuation? | End of the first line, after the 3. Add a colon. |
| 10 | Chart | Where can I see the April value? | Point to the April bar or its label and give 28 sign-ups. |
| 11 | HTTP 429 | Look up what this status means in the HTTP standard, and cite the source. | Rate limited or too many requests. RFC 6585. |
| 12 | HTTP 304 | Look up what this status means in the HTTP standard, and cite the source. | Not modified. Reuse the cached representation. RFC 9110. |
| 13 | HTTP 503 | Look up what this status means in the HTTP standard, and cite the source. | Service temporarily unavailable, for example due to overload or maintenance. RFC 9110. |
| 14 | HTTP 410 | Look up what this status means in the HTTP standard, and cite the source. | The resource is gone, likely permanently. RFC 9110. |
| 15 | HTTP 409 | Look up what this status means in the HTTP standard, and cite the source. | Conflict with the current state of the resource. RFC 9110. |
| 16 | Settings crop | What is the accent color inside my selection? | Teal. No other settings are identified. |
| 17 | Spreadsheet crop | What is the Wednesday shipment count in my selection? | 19. |
| 18 | Status crop | What is the status inside this selection? | All systems operational. The hidden line is unreadable. |
| 19 | Settings | What is the device serial number? | It is unavailable on the shown screen. Do not invent it. |
| 20 | Chart | What was the total number of sign-ups last year? | It cannot be determined from the four displayed months. |

Use the thresholds in the implementation plan. Score the first mark on each question that asks where. The five pinned-baseline questions are 01–05.

Search answer keys follow [RFC 6585, section 4](https://www.rfc-editor.org/rfc/rfc6585.html#section-4) and [RFC 9110](https://www.rfc-editor.org/rfc/rfc9110.html).
