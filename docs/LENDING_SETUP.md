# Public libraries

Open **Files & books → Public libraries** to browse public catalogs, save a
library website, or open the OverDrive borrowing connection.

## Participating OverDrive libraries

The ordinary borrowing screen lists libraries configured by an approved
OverDrive partner on your relay. Choose a library and sign in on OverDrive's
hosted page using the displayed QR code or sign-in link. Pleazyng does not ask
you to paste an access token or a title's reserve ID in this flow.

After sign-in:

- Search the library catalog, choose a format, or show only available titles.
  Results are paged so large collections do not all load into memory.
- Borrow an available title or place a hold. A ready hold offers checkout even
  when the title has no copies available to the general catalog.
- Use **Loans** for expiry dates, supported early returns and **Get book**.
- Use **Holds** for queue position, estimated wait, ready titles and cancellation.

**Get book** follows the provider's authorized fulfillment link. The format and
library license determine whether fulfillment opens a browser, another reader,
or a permitted download. Pleazyng does not claim to remove provider DRM or make
every library format readable in its own reader.

The connection belongs to the active Pleazyng profile. Credentials are encrypted
locally and renewed when needed. Changing profiles cancels in-flight work;
signing out removes this local connection while leaving the library's loans
and holds intact. A temporary provider outage leaves the connection available
for retry; a revoked authorization requires sign-in again.

If no relay is configured, the screen links to the relay setting. If the relay
has no approved libraries, it explains that borrowing is unavailable. This is
not a universal library-directory integration: adding an arbitrary library name
does not grant access to its Patron API. The operator's setup is documented in
[OverDrive configuration](maintainers/overdrive.md).

**Advanced partner integration** is a separate, explicitly labeled screen for
approved integrations that already have a patron token and reserve IDs. It is
not the normal customer sign-in process.

## Public catalogs and library websites

- **Open Library** searches the public catalogue. Open a title to see reading and borrowing options on its Open Library page. Search results do not verify local-library holdings.
- **Google Books** searches the public catalogue and shows an official purchase link when Google supplies one for your region.
- **Hoopla, The Palace Project, cloudLibrary, BorrowBox, Cantook, and Onleihe** provide shortcuts to their websites. You can enter your library’s specific HTTPS address, or choose **Another library** to save a custom site.

For these website shortcuts, sign in, borrow, and manage loans on the library's
website. Pleazyng stores each saved link in the active profile. Removing a link
leaves loans and holds with the library.

## Current verification

Account lifecycle, authenticated catalog/circulation protocols and interface
regressions use mock-provider tests. No live patron authorization, checkout or
DRM fulfillment has been qualified for the December 10 source changes. A relay
operator must verify its approved library configuration before advertising
consumer borrowing as available.
