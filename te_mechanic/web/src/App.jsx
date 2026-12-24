import { useEffect, useState } from 'react'
import { fetchNui, isEnvBrowser, useNuiEvent } from './hooks/useNui'
import { t } from './hooks/useLocale'
import { mockBurstEditor, mockCatalog, mockCustody, mockDiagnosis, mockOrders, mockPointEditor, mockTowCall, mockTows, mockTuneEditor, mockVehicleMenu, mockWorkshop } from './mock/mockData'
import { useEscape } from './hooks/useEscape'
import { mergeUpdate } from './boardUpdate'
import { Masthead, Panel, Scene, Tabs } from './components/ui'
import OrdersPanel from './features/orders/OrdersPanel'
import StoragePanel from './features/storage/StoragePanel'
import CatalogPanel from './features/catalog/CatalogPanel'
import DiagnosisPanel from './features/diagnosis/DiagnosisPanel'
import CustodyPanel from './features/custody/CustodyPanel'
import EstimatePanel from './features/estimate/EstimatePanel'
import ServiceBookPanel from './features/servicebook/ServiceBookPanel'
import DiscountPanel from './features/discounts/DiscountPanel'
import VehicleOrderPanel from './features/orders/VehicleOrderPanel'
import WorkHud from './features/hud/WorkHud'
import VehicleCondition from './features/hud/VehicleCondition'
import DynoPanel from './features/dyno/DynoPanel'
import VehiclePanel from './features/vehicle/VehiclePanel'
import TuneEditor from './features/vehicle/TuneEditor'
import InspectionPanel, { mockInspection } from './features/inspection/InspectionPanel'
import TowPanel from './features/tow/TowPanel'
import TowCallPanel from './features/tow/TowCallPanel'
import Toasts from './features/notify/Toasts'
import DialogPanel from './features/dialog/DialogPanel'

/**
 * The tablet at the counter.
 *
 * ESC hangs on this component and not on App: the handle belongs to the
 * topmost open window, and the tablet is only open while it is rendered.
 */
function Tablet({ workshop, section, onSection, onClose, children }) {
  useEscape(() => onClose())

  return (
    <Scene>
      <Panel className="te-panel--tablet">
        <Masthead
          accent
          icon="case"
          title={t('app.title')}
          sub={workshop}
          onClose={onClose}
        />

        <Tabs
          tabs={SECTIONS.map((entry) => ({ id: entry.id, label: t(`nav.${entry.id}`) }))}
          active={section}
          onSelect={onSection}
        />

        {children}
      </Panel>
    </Scene>
  )
}

// 'tow' sits next to the orders, not inside them: a tow order is not an
// order yet - it has no steps, no price and no vehicle in the workshop. It
// only becomes one once it is delivered.
const SECTIONS = [
  { id: 'orders', component: OrdersPanel },
  { id: 'tow', component: TowPanel },
  { id: 'storage', component: StoragePanel },
  { id: 'servicebook', component: ServiceBookPanel },
  { id: 'discounts', component: DiscountPanel },
]

export default function App() {
  const [payload, setPayload] = useState(null)
  const [catalog, setCatalog] = useState(null)
  const [diagnosis, setDiagnosis] = useState(null)
  const [custody, setCustody] = useState(null)
  const [estimate, setEstimate] = useState(null)
  const [vehicleOrder, setVehicleOrder] = useState(null)
  const [inspection, setInspection] = useState(null)
  const [vehicleMenu, setVehicleMenu] = useState(null)
  const [tuneEditor, setTuneEditor] = useState(null)
  const [towCall, setTowCall] = useState(null)
  const [dialog, setDialog] = useState(null)
  const [section, setSection] = useState('orders')
  const [hover, setHover] = useState(-1)
  const [expanded, setExpanded] = useState(false)

  useNuiEvent('open', setPayload)
  // Sent later while the tablet is open: whether the mechanic stands at the
  // storage and which tow orders are open. Same path as the vehicle menu
  // ('vehicleMenuUpdate') - a second message that overwrites the state
  // instead of rebuilding the window.
  useNuiEvent('update', (data) => setPayload((prev) => mergeUpdate(prev, data)))
  useNuiEvent('towCall', (data) => setTowCall(data.tow))
  useNuiEvent('vehicleOrder', setVehicleOrder)
  useNuiEvent('inspection', setInspection)
  useNuiEvent('close', () => {
    setPayload(null)
    setVehicleOrder(null)
  })
  useNuiEvent('catalog', setCatalog)
  useNuiEvent('vehicleMenu', (data) => setVehicleMenu(data.menu))
  useNuiEvent('vehicleMenuUpdate', (data) => setVehicleMenu(data.menu))
  useNuiEvent('vehicleMenuClose', () => setVehicleMenu(null))
  useNuiEvent('tuneEditor', (data) => setTuneEditor(data.editor))
  useNuiEvent('tuneEditorClose', () => setTuneEditor(null))
  useNuiEvent('diagnosis', setDiagnosis)
  useNuiEvent('custody', (data) => setCustody(data.custody))
  // The estimate REMOVES the diagnosis window instead of covering it.
  //
  // 'panel()' only ever shows ONE window, and the estimate comes before the
  // diagnosis there. Without this line the diagnosis stayed in the state
  // while the estimate covered it - and came back once the estimate was
  // answered. At exactly that moment Lua releases the mouse focus
  // ('estimateAnswer'), so the diagnosis window was visible but dead: not
  // clickable, not closable, ESC went to the pause menu. The only way out
  // was a reconnect.
  useNuiEvent('estimate', (data) => {
    setDiagnosis(null)
    setEstimate(data.estimate)
  })
  useNuiEvent('closeCatalog', () => setCatalog(null))
  useNuiEvent('dialog', (data) => setDialog(data.dialog))

  // The emergency exit '/uifix' (client/ui/nui.lua).
  //
  // 'close' deliberately only removes the tablet - it is the normal signal
  // that the mechanic closed his window and must not take an estimate on top
  // of it along.
  //
  // 'resetAll' is the opposite: it is only called when the player is stuck
  // and clears EVERY panel state. Without it, of all things, the window the
  // command was typed for stayed open.
  useNuiEvent('resetAll', () => {
    setPayload(null)
    setCatalog(null)
    setDiagnosis(null)
    setCustody(null)
    setEstimate(null)
    setVehicleOrder(null)
    setInspection(null)
    setVehicleMenu(null)
    setTuneEditor(null)
    setTowCall(null)
    setDialog(null)
  })

  function close() {
    // Has to go through the close callback as well, otherwise Lua never learns
    // the panel was dismissed: SetNuiFocus stays active and the player is stuck
    // with a dead cursor on an empty screen.
    fetchNui('close', {})
    setPayload(null)
  }

  // Only now: React adds the listeners above after the first render.
  useEffect(() => { window.TEUI.ready() }, [])

  useEffect(() => {
    if (!isEnvBrowser()) return

    // In the browser the scene surface sits behind the panels, in game the
    // GTA world - see app.css.
    document.documentElement.classList.add('is-browser')
    // Entry points for the browser preview: ?catalog opens the catalog,
    // ?tab=lager jumps to a section of the tablet, ?hud shows the work HUD
    // without the tablet in front. Only here, in the branch that runs outside
    // the game anyway.
    const params = new URLSearchParams(window.location.search)
    if (!params.has('hud')) {
      setPayload({
        workshop: mockWorkshop,
        identifier: 'char1:lena',
        tows: mockTows,
        carrying: null,
      })
    }
    if (params.has('catalog')) setCatalog(mockCatalog)
    if (params.has('tab')) setSection(params.get('tab'))
    if (params.has('diagnosis')) setDiagnosis(mockDiagnosis)
    if (params.has('custody')) setCustody(mockCustody)
    if (params.has('tow')) setTowCall({ ...mockTowCall, mode: params.get('tow') || 'call' })
    if (params.has('vehiclemenu')) setVehicleMenu(mockVehicleMenu)
    if (params.has('editor')) {
      const which = params.get('editor')
      if (which === 'burst') setTuneEditor(mockBurstEditor)
      else if (which === 'exhaust' || which === 'purge') setTuneEditor({ ...mockPointEditor, mode: which })
      else setTuneEditor(mockTuneEditor)
    }
    if (params.has('order')) {
      setVehicleOrder({ order: mockOrders[0], identifier: 'char1:lena' })
    }
    // ?inspection=valid|soon|expired|none|fake - the five cases an inspection
    // can show.
    if (params.has('inspection')) setInspection(mockInspection(params.get('inspection')))
  }, [])

  function panel() {
    // An open editor lies above the vehicle menu: you get out of it, not past
    // it.
    if (tuneEditor) {
      return (
        <TuneEditor
          editor={tuneEditor}
          onClose={() => {
            fetchNui('tuneEditorClose', {})
            setTuneEditor(null)
          }}
        />
      )
    }

    // The vehicle menu belongs to the driver and not to the workshop - so it
    // opens before everything else.
    if (vehicleMenu) {
      return (
        <VehiclePanel
          menu={vehicleMenu}
          onClose={() => {
            fetchNui('vehicleMenuClose', {})
            setVehicleMenu(null)
          }}
        />
      )
    }

    if (vehicleOrder) {
      return <VehicleOrderPanel payload={vehicleOrder} onClose={close} />
    }

    // The inspection sticker belongs to the POLICE and not to the workshop. It
    // therefore comes before the tablet: an officer who is also a mechanic
    // should not see his order board during a check.
    if (inspection) {
      return (
        <InspectionPanel
          payload={inspection}
          onClose={() => {
            fetchNui('inspectionClose', {})
            setInspection(null)
          }}
        />
      )
    }

    // The workshop choice when towing belongs to the CUSTOMER. It comes before
    // the tablet: a mechanic who breaks down himself should see his choice,
    // not his order board.
    if (towCall) {
      return (
        <TowCallPanel
          payload={towCall}
          onClose={(answered) => {
            if (!answered) fetchNui('towCallClose', {})
            setTowCall(null)
          }}
        />
      )
    }

    // The custody lot belongs to the CUSTOMER and not to the workshop - so it
    // opens before the tablet, not inside it.
    if (custody) {
      return (
        <CustodyPanel
          payload={custody}
          onClose={() => {
            fetchNui('custodyClose', {})
            setCustody(null)
          }}
        />
      )
    }

    // The estimate belongs to the CUSTOMER. It therefore opens before the
    // diagnosis window - a mechanic who sends himself one would otherwise keep
    // seeing his own list.
    if (estimate) {
      return (
        <EstimatePanel
          payload={estimate}
          onClose={(answered) => {
            if (!answered) fetchNui('estimateClose', {})
            setEstimate(null)
          }}
        />
      )
    }

    if (diagnosis) {
      return (
        <DiagnosisPanel
          payload={diagnosis}
          onClose={() => {
            fetchNui('diagnosisClose', {})
            setDiagnosis(null)
          }}
        />
      )
    }

    if (catalog) {
      return (
        <CatalogPanel
          payload={catalog}
          onClose={() => {
            fetchNui('catalogClose', {})
            setCatalog(null)
          }}
        />
      )
    }

    if (!payload) return null

    const Section = SECTIONS.find((entry) => entry.id === section).component

    // The tabs belong to the window, not to the view: the order board has its
    // own below. So only the navigation between the four sections is here.
    const body = (
      <Section
        payload={payload}
        identifier={payload.identifier}
        onHover={setHover}
        onExpanded={setExpanded}
      />
    )

    return (
      <Tablet
        workshop={payload.workshop?.label}
        section={section}
        onSection={setSection}
        onClose={close}
      >
        {body}
      </Tablet>
    )
  }

  // The work HUD does not hang on a panel: it runs while the mechanic stands
  // at the vehicle and everything else is closed. So it sits next to the
  // panel, not in one of its branches.
  //
  // The dyno likewise: it runs while measuring, has no focus and therefore
  // belongs in no branch of panel().
  //
  // The notifications for the same reason, one step stricter: they appear
  // while the player drives and must therefore have neither focus nor mouse
  // area (.mech-toasts in app.css).
  return (
    <>
      <WorkHud />
      <VehicleCondition />
      <DynoPanel />
      <Toasts />
      {panel()}
      {/* The confirmation lies ABOVE everything else, even above an open
          panel: it is the reason nothing moves on right now. So it sits
          after panel() and not in one of its branches. */}
      {dialog ? <DialogPanel spec={dialog} onDone={() => setDialog(null)} /> : null}
    </>
  )
}
