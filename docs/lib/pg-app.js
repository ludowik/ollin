// A program as an app of its own (the kiosk, views/play.js): the address that opens it, and what this address carries.
//
// An example is named by its file. A project is in the database of the browser, and an app added to the home screen of an iPhone or an iPad
// has a database of its own, empty: the address of a project therefore carries a copy of it, which serves when the database does not know it.

// Beyond this many characters an address is refused by a browser or another; the project then goes without its copy.
const LONGEST = 1000000

async function through(stream, bytes) {
  return new Uint8Array(await new Response(new Blob([bytes]).stream().pipeThrough(stream)).arrayBuffer())
}

function toBase64Url(bytes) {
  let text = ''
  for (let i = 0; i < bytes.length; i += 0x8000) text += String.fromCharCode.apply(null, bytes.subarray(i, i + 0x8000))
  return btoa(text).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '')
}

const fromBase64Url = (text) => Uint8Array.from(atob(text.replace(/-/g, '+').replace(/_/g, '/')), (c) => c.charCodeAt(0))

// The screenshots of the full-screen view are resources like the others: those the program does not name stay behind.
function neededResources(project) {
  const code = Object.values(project.files).join('\n')
  return Object.fromEntries(Object.entries(project.resources || {})
    .filter(([name]) => !/^capture-[\d-]+\.png$/.test(name) || code.includes(name)))
}

export async function projectAnchor(project) {
  const anchor = 'project/' + encodeURIComponent(project.id)
  const { id, name, entry, files, thumbnail } = project
  const text = JSON.stringify({ id, name, entry, files, thumbnail, resources: neededResources(project) })
  try {
    const copy = toBase64Url(await through(new CompressionStream('deflate-raw'), new TextEncoder().encode(text)))
    if (copy.length <= LONGEST) return anchor + '/' + copy
  } catch (_) {}      // a browser without CompressionStream
  return anchor
}

// The project of an address, or null. The database first: there, it is the project as it is today.
export async function projectOfAnchor(anchor, store) {
  const [kind, id, copy] = anchor.split('/')
  if (kind !== 'project' || !id) return null
  try {
    await store.init()
    const project = await store.getProject(decodeURIComponent(id))
    if (project) return project
  } catch (_) {}
  if (!copy) return null
  return JSON.parse(new TextDecoder().decode(await through(new DecompressionStream('deflate-raw'), fromBase64Url(copy))))
}

// Opens the kiosk to install what `anchor` names; its gate then leads back here. On the page rather than in the address, which the app keeps.
export function openToInstall(ctx, anchor) {
  window.__ollinInstallFrom = location.hash
  ctx.navigate('play', anchor)
}
