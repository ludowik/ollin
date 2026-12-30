// A program as an app of its own (the kiosk, views/play.js): the address that opens it, and what this address carries.
//
// An example is named by its file. A project is in the database of the browser, and an app added to the home screen of an iPhone or an iPad
// has a database of its own, empty: the address of a project therefore carries a copy of it, which serves when the database does not know it. In the database, the project is known by the
// moment it was created: its id follows its name, and another project may take the same.

const { bytesToB64 } = await import('./pg-run.js' + new URL(import.meta.url).search)

// Beyond this many characters an address is refused by a browser or another; the project then goes without its copy.
const LONGEST = 1000000

async function through(stream, bytes) {
  return new Uint8Array(await new Response(new Blob([bytes]).stream().pipeThrough(stream)).arrayBuffer())
}

const toBase64Url = (bytes) => bytesToB64(bytes).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '')
const fromBase64Url = (text) => Uint8Array.from(atob(text.replace(/-/g, '+').replace(/_/g, '/')), (c) => c.charCodeAt(0))

// The screenshots of the full-screen view are resources like the others: those the program does not name stay behind.
function neededResources(project) {
  const code = Object.values(project.files).join('\n')
  return Object.fromEntries(Object.entries(project.resources || {})
    .filter(([name]) => !/^capture-[\d-]+\.png$/.test(name) || code.includes(name)))
}

async function projectAnchor(project) {
  const anchor = 'project/' + encodeURIComponent(project.id) + '~' + project.createdAt
  const { id, name, entry, files, thumbnail } = project
  const text = JSON.stringify({ id, name, entry, files, thumbnail, resources: neededResources(project) })
  try {
    const copy = toBase64Url(await through(new CompressionStream('deflate-raw'), new TextEncoder().encode(text)))
    if (copy.length <= LONGEST) return anchor + '/' + copy
  } catch (_) {}      // a browser without CompressionStream
  return anchor
}

// Whether an address names a project without its copy: only this browser can open it.
export const lacksCopy = (anchor) => /^project\/[^/]+$/.test(anchor)

// The project of an address, or null. The database first: there, it is the project as it is today. The store is not initialised, which
// would create a first project in an empty database.
export async function projectOfAnchor(anchor, store) {
  const [kind, name, copy] = anchor.split('/')
  if (kind !== 'project' || !name) return null
  const [id, created] = name.split('~')
  const createdAt = Number(created)
  try {
    const same = createdAt && await store.getProject(decodeURIComponent(id))
    if (same && same.createdAt === createdAt) return same
    // It was renamed: only then is every project read.
    const found = createdAt && (await store.listProjects()).find((p) => p.createdAt === createdAt)
    if (found) return await store.getProject(found.id)
  } catch (_) {}
  if (!copy) return null
  return JSON.parse(new TextDecoder().decode(await through(new DecompressionStream('deflate-raw'), fromBase64Url(copy))))
}

// Opens the kiosk to install an example, or a project when there is no `exampleFile`; its gate then leads back here. On the page rather than in
// the address, which the app keeps.
export async function openToInstall(ctx, exampleFile, project) {
  const anchor = exampleFile ? 'sample/' + exampleFile : await projectAnchor(project)
  window.__ollinInstallFrom = location.hash
  ctx.navigate('play', anchor)
}
