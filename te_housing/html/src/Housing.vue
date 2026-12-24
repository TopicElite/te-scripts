<template>
<div class="form" v-show="screen.active || screen.contract">
    <div class="_ctn te-panel hs-panel" v-if="screen.active">
        <div class="_header te-masthead hs-masthead">
            <span class="te-masthead__scale" aria-hidden="true"></span>
            <div class="_left-header">
                <div class="_scriptinfo">
                  <div class="_info-title">
                      <div class="_title-icon">
                          <te-icon name="key" />
                      </div>
                      <div class="_title-text">
                          <span>{{ $t('house.title') }}</span>
                      </div>
                  </div>
                  <div class="_info-sub">
                      <span>{{ $t('house.subtitle') }}</span>
                  </div>
                </div>
                <div class="_category" v-if="currentPage !== 'agentmenu'">
                    <div class="_categorydot">
                        <te-icon name="dot" />
                    </div>
                    <div class="_category-list hs-tabs" role="tablist">
                        <div class="_mainmenu te-tab hs-tab" role="tab" :aria-selected="currentPage === 'mainmenu' ? 'true' : 'false'" @click="SwitchPage('mainmenu')" :class="{'is-active': currentPage === 'mainmenu'}">
                            <div class="_mainmenu-stroke">
                                <div class="_stroke">

                                </div>
                                <div class="_strokeblur"></div>
                            </div>
                            <div class="_mainmenu-icon">
                                <te-icon name="house" class="hs-icon--tile" />
                            </div>
                            <div class="_mainmenu-text">
                                <h1>{{ $t('house.category') }}</h1>
                                <span>{{ $t('house.tab_main') }}</span>
                            </div>
                            <div class="_arrow">
                                <te-icon name="chevron" />
                            </div>
                        </div>
                        <div class="_management te-tab hs-tab" role="tab" :aria-selected="currentPage === 'management' ? 'true' : 'false'" @click="SwitchPage('management')" :class="{'is-active': currentPage === 'management'}">
                            <div class="_management-stroke">
                                <div class="_stroke">

                                </div>
                                <div class="_strokeblur"></div>
                            </div>
                            <div class="_management-icon">
                                <te-icon name="wrench" class="hs-icon--tile" />
                            </div>
                            <div class="_management-text">
                                <h1>{{ $t('house.category') }}</h1>
                                <span>{{ $t('house.tab_management') }}</span>
                            </div>
                            <div class="_arrow">
                                <te-icon name="chevron" />
                            </div>
                        </div>
                        <div class="_warehouse te-tab hs-tab" role="tab" :aria-selected="currentPage === 'warehouse' ? 'true' : 'false'" @click="SwitchPage('warehouse')" :class="{'is-active': currentPage === 'warehouse'}">
                            <div class="_warehouse-stroke">
                                <div class="_stroke">

                                </div>
                                <div class="_strokeblur"></div>
                            </div>
                            <div class="_warehouse-icon">
                                <te-icon name="box" class="hs-icon--tile" />
                            </div>
                            <div class="_warehouse-text">
                                <h1>{{ $t('house.category') }}</h1>
                                <span>{{ $t('house.tab_warehouse') }}</span>
                            </div>
                            <div class="_arrow">
                                <te-icon name="chevron" />
                            </div>
                        </div>
                        <div class="_upkeep te-tab hs-tab" role="tab" :aria-selected="currentPage === 'upkeep' ? 'true' : 'false'" @click="SwitchPage('upkeep')" :class="{'is-active': currentPage === 'upkeep'}">
                            <div class="_upkeep-stroke">
                                <div class="_stroke">

                                </div>
                                <div class="_strokeblur"></div>
                            </div>
                            <div class="_upkeep-icon">
                                <te-icon name="drop" class="hs-icon--tile" />
                            </div>
                            <div class="_upkeep-text">
                                <h1>{{ $t('house.category') }}</h1>
                                <span>{{ $t('house.tab_upkeep') }}</span>
                            </div>
                            <div class="_arrow">
                                <te-icon name="chevron" />
                            </div>
                        </div>
                        <div class="_settings te-tab hs-tab" role="tab" :aria-selected="currentPage === 'settings' ? 'true' : 'false'" @click="SwitchPage('settings')" :class="{'is-active': currentPage === 'settings'}">
                            <div class="_settings-stroke">
                                <div class="_stroke">

                                </div>
                                <div class="_strokeblur"></div>
                            </div>
                            <div class="_settings-icon">
                                <te-icon name="gear" class="hs-icon--tile" />
                            </div>
                            <div class="_settings-text">
                                <h1>{{ $t('house.category') }}</h1>
                                <span>{{ $t('house.tab_settings') }}</span>
                            </div>
                            <div class="_arrow">
                                <te-icon name="chevron" />
                            </div>
                        </div>
                    </div>
                </div>
            </div>
            <div class="_right-header" @click="CloseUI()">
                <div class="_close-btn te-btn te-btn--ghost te-btn--icon" role="button" :aria-label="$t('common.close')">
                    <te-icon name="close" class="hs-icon--inset" />
                </div>
            </div>
        </div>

      <!-- Mainpage -->
      <div class="_mainpage-ctn" v-if="houseData !== '' && streetData !== ''" v-show="currentPage == 'mainmenu'">
          <div class="_left-mainpage">
              <div class="_header">
                  <div class="_header-icon">
                      <te-icon name="house" class="hs-icon--tile" />
                  </div>
                  <div class="_header-text">
                      <span>{{ $t('house.info_title') }}</span>
                  </div>
              </div>
              <div class="_housing-image" :style="{ backgroundImage: HousePhoto(houseData.image) }">
                  <div class="_housing-address hs-on-photo">
                      <div class="_address-icon">
                          <te-icon name="pin" />
                      </div>
                      <div class="_address-text">
                          <span>{{ streetData }} #{{ houseData.house_id }}</span>
                      </div>
                  </div>
                  <div class="_object-status te-status hs-on-photo">
                      <div class="_status-icon">
                          <te-icon name="lock" />
                      </div>
                      <div class="_status-text">
                            <span v-if="houseData.locked">{{ $t('house.locked') }}</span>
                            <span v-else>{{ $t('house.unlocked') }}</span>
                      </div>
                  </div>
              </div>
              <div class="_housing-owner">
                  <div class="_owner-left">
                      <div class="_left-stroke">
                          <div class="_stroke">

                          </div>
                          <div class="_strokeblur">

                          </div>
                      </div>
                      <div class="_left-text">
                          <h1>{{ houseData.ownerName }}</h1>
                          <span>{{ $t('house.warehouse_no', { id: houseData.house_id }) }}</span>
                      </div>
                  </div>
                  <div class="_owner-right te-status">
                      <div class="_alarm-status te-status__dot"></div>
                      <div class="_alarm-text">
                          <span>
                            {{ alarmData.stage === 0 ? $t('house.no_alarm') : $t('house.alarm_active') }}
                          </span>
                      </div>
                  </div>
              </div>
              <div class="_separator">
              </div>
              <div class="_last-payment">
                  <div class="_p-header">
                      <div class="_p-header-dot">
                          <te-icon name="dot" />
                      </div>
                      <div class="_p-header-text">
                          <span>{{ $t('payment.last') }}</span>
                      </div>
                  </div>
                  <div class="_payment-list">
                        <div class="_payment-none" v-if="lastPaymentData.length === 0">
                            <span>{{ $t('payment.none') }}</span>
                        </div>
                        <div 
                            class="_payment" 
                            :class="payment.state === 'success' ? 'success' : 'failed'"
                            v-for="(payment, index) in lastPaymentData" 
                            :key="index"
                        >
                          <div class="_payment-stroke">
                              <div class="_stroke"></div>
                              <div class="_strokeblur"></div>
                          </div>
                          <div class="_payment-left">
                              <div class="_mieter">
                                  <div class="_mieter-icon">
                                      <te-icon name="person" class="hs-icon--tile" />
                                  </div>
                                  <div class="_mieter-text">
                                      <span>{{ $t('payment.payer') }}</span>
                                  </div>
                              </div>
                              <div class="_zahlart">
                                  <div class="_zahlart-icon">
                                      <te-icon name="card" class="hs-icon--tile" />
                                  </div>
                                  <div class="_zahlart-text">
                                      <span>{{ $t('payment.method') }}</span>
                                  </div>
                              </div>
                              <div class="_zahlung">
                                  <div class="_zahlung-icon">
                                      <te-icon name="cash" class="hs-icon--tile" />
                                  </div>
                                  <div class="_zahlung-text">
                                      <span>{{ $t('payment.amount') }}</span>
                                  </div>
                              </div>
                              <div class="_datum">
                                  <div class="_datum-icon">
                                      <te-icon name="clock" class="hs-icon--tile" />
                                  </div>
                                  <div class="_datum-text">
                                      <span>{{ $t('common.date_caps') }}</span>
                                  </div>
                              </div>
                              <div class="_absender">
                                  <div class="_absender-icon">
                                      <te-icon name="mail" class="hs-icon--tile" />
                                  </div>
                                  <div class="_absender-text">
                                      <span>{{ $t('payment.purpose') }}</span>
                                  </div>
                              </div>
                              <div class="_status">
                                  <div class="_status-icon">
                                      <te-icon name="info" class="hs-icon--tile" />
                                  </div>
                                  <div class="_status-text">
                                      <span>{{ $t('common.status_caps') }}</span>
                                  </div>
                              </div>
                          </div>
                          <div class="_payment-right">
                              <div class="_mieter-text">
                                  <span>{{ payment.renter }}</span>
                              </div>
                              <div class="_zahlart-text">
                                  <span>{{ payment.payment === 'bank' ? $t('payment.bank') : $t('payment.cash') }}</span>
                              </div>
                              <div class="_zahlung-text">
                                  <div class="_zahlungtext-icon">
                                      <te-icon name="coin" class="hs-icon--tile" />
                                  </div>
                                  <div class="_zahlungtext-text">
                                      <span class="te-num">{{ formatMoney(payment.amount) }}</span>
                                  </div>
                              </div>
                              <div class="_datum-text">
                                  <span class="te-num">{{ DayText(payment.date) }}</span>
                              </div>
                              <div class="_absender-text">
                                  <span>{{ payment.sender }}</span>
                              </div>
                              <div class="_status-text te-status" :class="{ 'te-status--alert': payment.state !== 'success' }">
                                <span class="te-status__dot"></span>
                                <span>
                                    {{ payment.state === 'success' ? $t('payment.success') : $t('payment.failed') }}
                                </span>
                              </div>
                          </div>
                      </div>
                  </div>
              </div>
          </div>
          
            <div class="_right-mainpage">
                <div class="_mailbox">
                    <div class="_mail-header">
                        <div class="_header-icon">
                            <te-icon name="mail" class="hs-icon--tile" />
                        </div>
                        <div class="_header-text">
                            <span>{{ $t('mail.title') }}</span>
                        </div>
                    </div>
                    <div class="_mail-list">
                        <div class="_mail-item" :class="{ 'anonym': posts.type === 'document' }" v-for="(posts, index) in postsData" :key="index">
                            <div class="_item-content">
                              <div class="_left-content">
                                    <div class="_content-stroke">
                                        <div class="_stroke"></div>
                                        <div class="_strokeblur"></div>
                                    </div>

                                        <div class="_content-icon" v-if="posts.type !== 'document'">
                                            <te-icon name="idc" class="hs-icon--tile-lg" />
                                        </div>
                                        <div class="_content-icon" v-else>
                                        <te-icon name="person" class="hs-icon--tile-lg" />
                                        </div>

                                    <div class="_content-text">
                                        <h1>{{ posts.type === 'note' ? $t('mail.note') : posts.type === 'warrant' ? $t('mail.warrant') : $t('mail.document') }}</h1>
                                        <span>{{ posts.type === 'note' ? $t('mail.note_from', { name: posts.sender }) : posts.type === 'warrant' ? $t('mail.warrant_for', { name: houseData.ownerName }) : posts.type === 'document' ? posts.titel : '' }}</span>
                                    </div>
                                </div>
                                <div class="_right-content">
                                    <div class="_right-stroke"></div>
                                    <div class="_right-date">
                                        <span class="te-num">{{ DayText(posts.date) }}</span>
                                    </div>
                                    <div class="_right-btn hs-press">
                                        <te-icon name="more" />
                                    </div>
                                </div>
                            </div>
                            <div class="_item-message">
                                <div class="_message-stroke"></div>

                                <div class="_message-files" v-if="posts.type === 'document'">
                                    <div class="_file-item" @click="OpenWebsite(posts.link)">
                                        <div class="_item-icon">
                                            <te-icon name="file" class="hs-icon--tile" />
                                        </div>
                                        <div class="_item-text">
                                            <span>{{ $t('mail.document_file') }}</span>
                                        </div>
                                    </div>
                                </div>

                                <div class="_message-stroke" v-if="posts.type === 'document'"></div>

                                <div class="_message-text">
                                    <span>{{ posts.message }}</span>
                                </div>
                                <div class="_message-delete te-btn te-btn--danger te-btn--sm" @click="DeletePost(posts.id)">
                                    <span>{{ $t('mail.delete') }}</span>
                                </div>
                            </div>
                        </div>
                    </div>
                    <div class="_mail-empty" v-if="postsData.length === 0">
                        <div class="_empty-icon">
                            <te-icon name="info" />
                        </div>
                        <div class="_empty-text">
                            <h1>{{ $t('common.information') }}</h1>
                            <span>{{ $t('common.nothing_here') }}</span>
                        </div>
                    </div>
              </div>
                <div class="_bell">
                    <div class="_bell-header">
                        <div class="_header-icon">
                            <te-icon name="bell" class="hs-icon--tile" />
                        </div>
                        <div class="_header-text">
                            <span>{{ $t('bell.title') }}</span>
                        </div>
                    </div>
                    <div class="_bell-list">
                        <div class="_bell-item" v-for="(bell, index) in ringBellData" :key="index">
                            <div class="_item-header">
                                <div class="_left-header">
                                    <div class="_left-stroke">
                                        <div class="_stroke" :style="{ 'background-color': iconColors[bellSign.colour] }"></div>
                                        <div class="_strokeblur"></div>
                                    </div>
                                    <div class="_left-icon" :fill="iconColors[bellSign.colour] || iconColors['red']">
                                        <svg viewBox="0 0 32 32" fill="none" xmlns="http://www.w3.org/2000/svg">
                                            <rect width="32" height="32" rx="3" :fill="iconColors[bellSign.colour] || iconColors['red']"/>
                                            <rect x="4.25" y="4.25" width="23.5" height="23.5" rx="1.75" stroke="white" stroke-opacity="0.1" stroke-width="0.5"/>
                                            
                                            <g transform="translate(5, 5)">
                                                <path :d="iconPaths[bellSign.icon] || iconPaths['icon_1']" fill="white"/>
                                            </g>
                                        </svg>
                                    </div>
                                    <div class="_left-text">
                                        <h1>{{ bell.job.label }}</h1>
                                        <span>{{ bell.rpname }}</span>
                                    </div>
                                </div>
                                <div class="_right-header">
                                    <div class="_right-stroke">

                                    </div>
                                    <div class="_right-date">
                                        <span class="te-num">{{ bell.date }}</span>
                                    </div>
                                </div>
                            </div>
                            <div class="_item-stroke"></div>
                            <div class="_item-buttons">
                                <div class="_accept te-btn te-btn--secondary te-btn--sm" @click="InteractBell('accept', bell)">
                                    <span>{{ $t('bell.accept') }}</span>
                                </div>
                                <div class="_cancel te-btn te-btn--ghost te-btn--sm" @click="InteractBell('decline', bell)">
                                    <span>{{ $t('bell.decline') }}</span>
                                </div>
                            </div>
                        </div>
                    </div>
                    <div class="_bell-empty" v-if="ringBellData.length === 0">
                        <div class="_empty-icon">
                            <te-icon name="info" />
                        </div>
                        <div class="_empty-text">
                            <h1>{{ $t('common.information') }}</h1>
                            <span>{{ $t('common.nothing_here') }}</span>
                        </div>
                    </div>
              </div>
          </div>
      </div>

      <!-- Manage Page -->
        <div class="_manage-ctn" v-show="currentPage === 'management'">
          <div class="_manage-header">
              <div class="_header-icon">
                  <te-icon name="wrench" class="hs-icon--tile" />
              </div>
              <div class="_header-text">
                  <span>{{ $t('member.title') }}</span>
              </div>
          </div>
          <div class="_manage-search">
              <div class="_searchbar te-field hs-field--row">
                  <div class="_left-search">
                      <div class="_search-stroke">
                          <div class="_stroke"></div>
                          <div class="_strokeblur"></div>
                      </div>
                      <div class="_search-icon">
                          <te-icon name="search" class="hs-icon--tile-lg" />
                      </div>
                      <div class="_search-input">
                          <input type="text" :placeholder="$t('common.search')" v-model="memberSearch" /> 
                      </div>
                  </div>
              </div>
              <div class="_filter">
                  <div class="_name-filter">
                      <div class="_name-icon">
                          <te-icon name="person" class="hs-icon--tile" />
                      </div>
                      <div class="_name-text">
                          <span>{{ $t('member.name_caps') }}</span>
                      </div>
                      <div class="_name-arrow hs-press">
                          <te-icon name="chevron" />
                      </div>
                  </div>

                  <div class="_rank-filter">
                      <div class="_rank-icon">
                          <te-icon name="shield" class="hs-icon--tile" />
                      </div>
                      <div class="_rank-text">
                          <span>{{ $t('member.rank') }}</span>
                      </div>
                      <div class="_rank-arrow hs-press">
                          <te-icon name="chevron" />
                      </div>
                  </div>

                  <div class="_beitritt-filter">
                      <div class="_beitritt-icon">
                          <te-icon name="clock" class="hs-icon--tile" />
                      </div>
                      <div class="_beitritt-text">
                          <span>{{ $t('member.joined') }}</span>
                      </div>
                      <div class="_beitritt-arrow hs-press">
                          <te-icon name="chevron" />
                      </div>
                  </div>

                  <div class="_rechte-filter">
                      <div class="_rechte-icon">
                          <te-icon name="key" class="hs-icon--tile" />
                      </div>
                      <div class="_rechte-text">
                          <span>{{ $t('member.rights') }}</span>
                      </div>
                      <div class="_rechte-arrow hs-press">
                          <te-icon name="chevron" />
                      </div>
                  </div>

                  <div class="_status-filter">
                      <div class="_status-icon">
                          <te-icon name="dot" class="hs-icon--tile" />
                      </div>
                      <div class="_status-text">
                          <span>{{ $t('common.status_caps') }}</span>
                      </div>
                      <div class="_status-arrow hs-press">
                          <te-icon name="chevron" />
                      </div>
                  </div>
              </div>
              <div class="_separator">

              </div>
          </div>
          <div class="_member-list">
              <div class="_member-item" v-for="(member, memberIndex) in SearchMember" :key="memberIndex">
                  <div class="_item-name">
                      <div class="_name-stroke">
                          <div class="_stroke"></div>
                          <div class="_strokeblur"></div>
                      </div>
                      <div class="_name-icon">
                          <te-icon name="person" class="hs-icon--tile-lg" />
                      </div>
                      <div class="_name-text">
                          <span>{{ member.name }}</span>
                      </div>
                  </div>
                  <div class="_item-rank">
                      <span>{{ GetRankLabel(member.keyType) }}</span>
                  </div>
                  <div class="_item-beitritt">
                      <span class="te-num">{{ DayText(member.date) }}</span>
                  </div>
                  <div class="_item-rechte">
                      <span>{{ RightsSummary(member) }}</span>
                  </div>
                  <div class="_item-status te-status" :class="{'online': member.status === 'Online' }"><span class="te-status__dot"></span>
                      <span>{{ StatusLabel(member.status) }}</span>
                  </div>
                  <button type="button" class="_item-edit hs-rowbtn te-btn te-btn--secondary te-btn--icon"
                      :title="$t('member.edit', { name: member.name })" :aria-label="$t('member.edit', { name: member.name })"
                      @click="OpenPopUp('memberManage', member)"
                  >
                      <te-icon name="more" />
                  </button>
              </div>
              <div class="_member-sep"></div>
              <div class="_no-entry">
                  <div class="_entry-header">
                      <div class="_header-icon">
                          <te-icon name="key" />
                      </div>
                      <div class="_header-text">
                          <span>{{ $t('member.no_more') }}</span>
                      </div>
                  </div>
                  <div class="_entry-button te-btn te-btn--primary te-btn--sm" @click="OpenPopUp('memberInvite')">
                      <span>{{ $t('member.invite') }}</span>
                  </div>
              </div>
          </div>
        </div>

      <!-- Warehouse Page -->

        <div class="_warehouse-ctn" v-show="currentPage === 'warehouse'" v-if="warehouse">
          <div class="_warehouse-inv">
              <div class="_wareinv-header" data-te-mesh data-mesh-density="1.8">
                  <!-- Two storages per house, the second one is bought on top. They are opened where they stand in the house. -->
                  <div class="hs-storebar">
                      <div class="te-segment">
                          <button type="button" :class="{ 'is-active': warehouse.overview.index === 1 }" @click="SwitchWarehouse(1)">{{ $t('warehouse.storage_n', { n: 1 }) }}</button>
                          <button type="button" :class="{ 'is-active': warehouse.overview.index === 2 }" @click="SwitchWarehouse(2)">{{ $t('warehouse.storage_n', { n: 2 }) }}</button>
                      </div>
                      <div class="hs-storebar__move" v-if="warehouse.overview.mayPlace">
                          <div class="te-btn te-btn--secondary te-btn--sm" @click="PlaceSpot('menu')">
                              <span>{{ $t('warehouse.move_menu') }}</span>
                          </div>
                          <div class="te-btn te-btn--secondary te-btn--sm" @click="PlaceSpot('wardrobe')">
                              <span>{{ $t('warehouse.move_wardrobe') }}</span>
                          </div>
                      </div>
                  </div>
                  <div class="hs-storenote" v-if="WarehouseBought">
                      <span v-if="WarehousePlaced">{{ $t('warehouse.placed_here') }}</span>
                      <span v-else>{{ $t('warehouse.not_placed') }}</span>
                  </div>
                  <div class="hs-storenote" v-else>
                      <span>{{ $t('warehouse.second_info') }}</span>
                  </div>
                  <div class="_header-infos" v-if="WarehouseBought">
                      <div class="_header-capacity _capacity-weight">
                          <div class="_capacity-left">
                              <div class="_left-stroke">
                                  <div class="_stroke"></div>
                                  <div class="_strokeblur"></div>
                              </div>
                              <div class="_left-icon">
                                  <te-icon name="box" class="hs-icon--tile-lg" />
                              </div>
                              <div class="_left-text">
                                  <span>{{ $t('warehouse.capacity') }} {{ $t('warehouse.weight', { used: formatWeight(GetWarehouseInfo('weightWarehouse').min), max: formatWeight(GetWarehouseInfo('weightWarehouse').max), percent: GetWarehouseInfo('capWarehouse') }) }}</span>
                              </div>
                          </div>
                          <div class="_capacity-right">
                              <div class="_right-lower">
                                  <div class="_lower-fill" :style="{ width: GetWarehouseInfo('capWarehouse') + '%' }"></div>
                              </div>
                          </div>
                      </div>
                      <div class="_header-capacity _capacity-slots">
                          <div class="_capacity-left">
                              <div class="_left-stroke">
                                  <div class="_stroke"></div>
                                  <div class="_strokeblur"></div>
                              </div>
                              <div class="_left-icon">
                                  <te-icon name="up" class="hs-icon--tile-lg" />
                              </div>
                              <div class="_left-text">
                                  <span v-if="GetWarehouseInfo('slots').current < GetWarehouseInfo('slots').max">{{ $t('warehouse.upgrades_left', { count: GetWarehouseInfo('slots').max - GetWarehouseInfo('slots').current }) }}</span>
                                  <span v-else>{{ $t('warehouse.max_reached') }}</span>
                              </div>
                          </div>
                      </div>
                  </div>
                  <div class="_header-stroke"></div>
                  <div class="_header-btns" v-if="WarehouseBought">
                      <div class="_open-btn te-btn te-btn--primary te-btn--sm" :class="{ deactivated: !warehouse.overview.mayPlace }" @click="PlaceSpot('storage' + warehouse.overview.index)">
                          <span>{{ WarehousePlaced ? $t('warehouse.move') : $t('warehouse.place') }}</span>
                      </div>
                      <div class="_upgrade-btn te-btn te-btn--secondary te-btn--sm" v-if="GetWarehouseInfo('slots').current < GetWarehouseInfo('slots').max" @click="UpgradeWarehouse">
                          <span>{{ $t('warehouse.upgrade') }} · {{ formatMoney(warehouse.overview.upgradePrice) }}</span>
                      </div>
                      <div class="_upgrade-btn te-btn te-btn--secondary te-btn--sm deactivated" v-else>
                          <span>{{ $t('warehouse.max_level') }}</span>
                      </div>
                  </div>
                  <div class="_header-btns" v-else>
                      <div class="_open-btn te-btn te-btn--primary te-btn--sm" @click="BuySecondWarehouse">
                          <span>{{ $t('warehouse.buy_second') }} · {{ formatMoney(warehouse.overview.secondPrice) }}</span>
                      </div>
                  </div>
              </div>
            </div>
        </div>

      <!-- Upkeep -->

      <div class="_upkeep-ctn" v-show="currentPage === 'upkeep'">
          <div class="_upkeep-header">
              <div class="_header-icon">
                  <te-icon name="drop" class="hs-icon--tile" />
              </div>
              <div class="_header-text">
                  <span>{{ $t('house.tab_upkeep') }}</span>
              </div>
          </div>

          <div class="up-body" v-if="upkeep.loaded">
              <p class="up-none te-meta" v-if="!upkeep.plant && !upkeep.defects && !upkeep.power">{{ $t('upkeep.nothing') }}</p>

              <template v-else>
                  <section class="up-card up-state">
                      <div class="up-state__figure">
                          <span class="te-num">{{ upkeep.condition }}</span><span class="up-state__unit">%</span>
                      </div>
                      <div class="up-state__side">
                          <span class="te-label">{{ $t('upkeep.condition') }}</span>
                          <div class="up-gauge">
                              <i :class="ConditionTone" :style="{ transform: 'scaleX(' + (upkeep.condition / 100) + ')' }"></i>
                          </div>
                          <span class="te-meta">{{ $t('upkeep.condition_hint') }}</span>
                      </div>
                  </section>

                  <div class="up-pair">
                      <section class="up-card" v-if="upkeep.plant">
                          <header class="up-card__head">
                              <h2 class="te-h3">{{ $t('upkeep.plants', { count: upkeep.plant.count }) }}</h2>
                              <span class="te-status" :class="PlantChip.tone">{{ PlantChip.text }}</span>
                          </header>
                          <p class="te-text">{{ upkeep.plant.text }}. {{ $t('upkeep.plant_since', { since: upkeep.plant.since }) }}</p>
                          <div class="up-actions" v-if="upkeep.plant.dead > 0">
                              <button type="button" class="te-btn te-btn--secondary te-btn--sm" :disabled="upkeep.busy" @click="UpkeepAct('housing/upkeepPlant', { price: upkeep.plant.price })">{{ $t('upkeep.replace_dead') }} · {{ formatMoney(upkeep.plant.price) }}</button>
                          </div>
                      </section>

                      <section class="up-card" v-if="upkeep.defects">
                          <header class="up-card__head">
                              <h2 class="te-h3">{{ $t('upkeep.defects') }}</h2>
                              <span class="te-status" :class="DefectChip.tone">{{ DefectChip.text }}</span>
                          </header>
                          <p class="te-text">{{ DefectText }}</p>
                          <div class="up-actions" v-if="upkeep.defects.price > 0">
                              <button type="button" class="te-btn te-btn--secondary te-btn--sm" :disabled="upkeep.busy" @click="UpkeepAct('housing/upkeepCraftsman', { price: upkeep.defects.price })">{{ $t('upkeep.craftsman') }} · {{ formatMoney(upkeep.defects.price) }}</button>
                          </div>
                      </section>
                  </div>

                  <section class="up-card" v-if="upkeep.power">
                      <header class="up-card__head">
                          <h2 class="te-h3">{{ $t('upkeep.power') }}</h2>
                          <span class="te-status" :class="upkeep.power.on ? '' : 'te-status--alert'">{{ upkeep.power.on ? $t('upkeep.credit') : $t('upkeep.cut_off') }}</span>
                      </header>
                      <p class="te-text" v-if="upkeep.power.on">{{ $t('upkeep.credit_left', { left: upkeep.power.left, ends: upkeep.power.ends }) }}</p>
                      <p class="te-text" v-else>{{ upkeep.power.storage ? $t('upkeep.empty_storage') : $t('upkeep.empty') }}</p>
                      <div class="up-actions">
                          <button type="button" class="te-btn te-btn--sm" v-for="(pack, index) in upkeep.power.packages" :key="pack.days" :class="!upkeep.power.on && index === 0 ? 'te-btn--primary' : 'te-btn--secondary'" :disabled="upkeep.busy" @click="UpkeepAct('housing/upkeepCharge', { choice: index + 1, days: pack.days, price: pack.price })">{{ $t('common.days', { count: pack.days }) }} · {{ formatMoney(pack.price) }}</button>
                      </div>
                      <div class="up-standing" v-if="upkeep.owner">
                          <div class="up-standing__text">
                              <span class="te-label">{{ upkeep.power.auto ? $t('upkeep.standing_on') : $t('upkeep.standing_off') }}</span>
                              <span class="te-meta">{{ $t('upkeep.standing_text', { days: upkeep.power.standing.days, price: formatMoney(upkeep.power.standing.price), hours: upkeep.power.standing.under }) }}</span>
                          </div>
                          <button type="button" class="te-btn te-btn--sm" :class="upkeep.power.auto ? 'te-btn--danger' : 'te-btn--secondary'" :disabled="upkeep.busy" @click="UpkeepAct('housing/upkeepStanding', { on: !upkeep.power.auto })">{{ upkeep.power.auto ? $t('upkeep.standing_stop') : $t('upkeep.standing_start') }}</button>
                      </div>
                  </section>
              </template>
          </div>
      </div>

      <!-- Settings Page -->

      <div class="_settings-ctn" v-show="currentPage === 'settings'">
          <div class="_settings-header">
              <div class="_header-icon">
                  <te-icon name="gear" class="hs-icon--tile" />
              </div>
              <div class="_header-text">
                  <span>{{ $t('house.tab_settings') }}</span>
              </div>
          </div>
          <div class="_settings-info" data-te-mesh data-mesh-density="2.4">
              <div class="_info-left">
                  <div class="_left-stroke">
                      <div class="_stroke"></div>
                      <div class="_strokeblur"></div>
                  </div>
                  <div class="_left-text">
                      <h1>{{ IsBought ? $t('settings.owner', { name: houseData.ownerName }) : $t('settings.tenant', { name: houseData.ownerName }) }}</h1>
                      <span>{{ $t('house.warehouse_no', { id: houseData.house_id }) }}</span>
                  </div>
              </div>
              <div class="_info-right">
                  <div class="_payment-date">
                      <div class="_date-stroke">

                      </div>
                      <div class="_date-text">
                          <h1>{{ $t('settings.next_due') }}</h1>
                          <span v-if="contractData.type === 'rented'" :class="contractData.isOverdue ? '_rent-overdue' : '_rent-paid'">
                              {{ DayText(contractData.nextDue) }} · {{ contractData.isOverdue ? $t('common.overdue') : $t('common.paid') }}
                          </span>
                          <span v-else>{{ $t('common.none') }}</span>
                      </div>
                  </div>
                  <div class="_payment-option">
                      <div class="_option-stroke">

                      </div>
                      <div class="_option-text">
                          <h1>{{ $t('settings.payment_option') }}</h1>
                          <span v-if="paymentData === 'bank'">{{ $t('payment.bank') }}</span>
                          <span v-else>{{ $t('payment.cash') }}</span>
                      </div>
                  </div>
              </div>
          </div>
          <div class="_settings-stroke"></div>
          <div class="_bell-info">
              <div class="_bellschild-ctn">
                  <div class="_bells-header">
                      <div class="_header-left">
                          <div class="_left-icon">
                              <te-icon name="bell" class="hs-icon--tile" />
                          </div>
                          <div class="_left-text">
                              <span>{{ $t('settings.bell_sign') }}</span>
                          </div>
                      </div>
                      <div class="_header-right">
                          <div class="_right-arrow">
                              <te-icon name="chevron" />
                          </div>
                          <div class="_right-text">
                              <span>{{ $t('settings.configurable') }}</span>
                          </div>
                      </div>
                  </div>
                  <div class="_bells-stroke"></div>
                    <div class="_bells-settings">
                      <div class="_bs-header">
                          <div class="_header-left">
                              <div class="_left-stroke">
                                  <div class="_stroke" :style="{ 'background-color': iconColors[bellSign.colour] }"></div>
                                  <div class="_strokeblur"></div>
                              </div>
                              <div class="_left-icon" :fill="iconColors[bellSign.colour] || iconColors['red']">
                                <svg viewBox="0 0 32 32" fill="none" xmlns="http://www.w3.org/2000/svg">
                                    <rect width="32" height="32" rx="3" :fill="iconColors[bellSign.colour] || iconColors['red']"/>
                                    <rect x="4.25" y="4.25" width="23.5" height="23.5" rx="1.75" stroke="white" stroke-opacity="0.1" stroke-width="0.5"/>
                                    
                                    <g transform="translate(5, 5)">
                                        <path :d="iconPaths[bellSign.icon] || iconPaths['icon_1']" fill="white"/>
                                    </g>
                                </svg>
                              </div>
                              <div class="_left-text">
                                  <h1>{{ $t('settings.bell_sign_caps') }}</h1>
                                  <span>{{ $t('settings.warehouse_id', { id: houseData.house_id }) }}</span>
                              </div>
                          </div>
                      </div>
                      <div class="_stroke-1">

                      </div>
                      <div class="_icon-choice">
                          <div class="_choice-left">
                                <div class="_left-icon">
                                    <svg viewBox="0 0 22 22" fill="none" xmlns="http://www.w3.org/2000/svg"><rect width="22" height="22" rx="2" fill="white" fill-opacity="0.05"/><path :d="iconPaths[bellSign.icon] || iconPaths['icon_1']" fill="currentColor"/></svg>
                                </div>
                                <div class="_left-text">
                                    <span>{{ $t('settings.icon') }}</span>
                                </div>
                          </div>
                          <div class="_choice-right">
                              <div class="_icon-1 hs-press" @click="bellSign.icon = 'icon_1'" :class="{ 'is-selected': bellSign.icon === 'icon_1' }">
                                  <svg viewBox="0 0 22 22" fill="none" xmlns="http://www.w3.org/2000/svg"><rect width="22" height="22" rx="2" fill="white" fill-opacity="0.05"/><path d="M10.9998 15.6666L11.4432 13.9166C9.5415 13.7941 7.844 12.9833 7.354 11.9216C7.3015 12.2016 7.22567 12.4583 7.109 12.6508C6.724 13.3333 5.94234 13.3333 5.1665 13.3333C5.80817 13.3333 6.0415 12.4175 6.0415 11.2916C6.0415 10.1658 5.80817 9.24996 5.1665 9.24996C5.94234 9.24996 6.724 9.24996 7.109 9.93246C7.22567 10.125 7.3015 10.3816 7.354 10.6616C7.73317 9.83329 8.85317 9.16246 10.2182 8.85329L9.24984 6.91663C10.4165 6.91663 11.5832 6.91663 12.359 7.30746C13.0182 7.63413 13.3973 8.24079 13.7357 8.88829C15.439 9.29663 16.8332 10.2183 16.8332 11.2916C16.8332 12.3883 15.3748 13.3333 13.6248 13.7183C13.1407 14.36 12.6682 14.955 12.2657 15.2758C11.7757 15.6666 11.3907 15.6666 10.9998 15.6666ZM13.9165 10.4166C13.7618 10.4166 13.6134 10.4781 13.504 10.5875C13.3946 10.6969 13.3332 10.8452 13.3332 11C13.3332 11.1547 13.3946 11.303 13.504 11.4124C13.6134 11.5218 13.7618 11.5833 13.9165 11.5833C14.0712 11.5833 14.2196 11.5218 14.329 11.4124C14.4384 11.303 14.4998 11.1547 14.4998 11C14.4998 10.8452 14.4384 10.6969 14.329 10.5875C14.2196 10.4781 14.0712 10.4166 13.9165 10.4166Z" fill="currentColor"/></svg>
                              </div>
                              <div class="_icon-2 hs-press" @click="bellSign.icon = 'icon_2'" :class="{ 'is-selected': bellSign.icon === 'icon_2' }">
                                  <svg viewBox="0 0 22 22" fill="none" xmlns="http://www.w3.org/2000/svg"><rect width="22" height="22" rx="2" fill="white" fill-opacity="0.05"/><path d="M7.49984 5.75C7.65455 5.75 7.80292 5.81146 7.91232 5.92085C8.02171 6.03025 8.08317 6.17862 8.08317 6.33333V6.84667C8.7015 6.59 9.5415 6.33333 10.4165 6.33333C12.1665 6.33333 12.1665 7.5 13.3332 7.5C15.0832 7.5 15.6665 6.33333 15.6665 6.33333V11C15.6665 11 15.0832 12.1667 13.3332 12.1667C11.5832 12.1667 11.5832 11 10.4165 11C8.6665 11 8.08317 12.1667 8.08317 12.1667V16.25H6.9165V6.33333C6.9165 6.17862 6.97796 6.03025 7.08736 5.92085C7.19675 5.81146 7.34513 5.75 7.49984 5.75Z" fill="currentColor"/></svg>
                              </div>
                              <div class="_icon-3 hs-press" @click="bellSign.icon = 'icon_3'" :class="{ 'is-selected': bellSign.icon === 'icon_3' }">
                                  <svg viewBox="0 0 22 22" fill="none" xmlns="http://www.w3.org/2000/svg"><rect width="22" height="22" rx="2" fill="white" fill-opacity="0.05"/><path d="M5.75 11.5834C5.75 12.9758 6.30312 14.3111 7.28769 15.2957C8.27226 16.2802 9.60761 16.8334 11 16.8334C11 13.9167 8.64917 11.5834 5.75 11.5834ZM11 7.20837C11.3868 7.20837 11.7577 7.36202 12.0312 7.63551C12.3047 7.909 12.4583 8.27993 12.4583 8.66671C12.4583 9.05348 12.3047 9.42441 12.0312 9.6979C11.7577 9.9714 11.3868 10.125 11 10.125C10.6132 10.125 10.2423 9.9714 9.9688 9.6979C9.69531 9.42441 9.54167 9.05348 9.54167 8.66671C9.54167 8.27993 9.69531 7.909 9.9688 7.63551C10.2423 7.36202 10.6132 7.20837 11 7.20837ZM7.26667 9.97921C7.26667 10.366 7.42031 10.7369 7.6938 11.0104C7.96729 11.2839 8.33823 11.4375 8.725 11.4375C9.03417 11.4375 9.32 11.3384 9.54167 11.1809C9.54167 11.2159 9.54167 11.2509 9.54167 11.2917C9.54167 11.6785 9.69531 12.0494 9.9688 12.3229C10.2423 12.5964 10.6132 12.75 11 12.75C11.3868 12.75 11.7577 12.5964 12.0312 12.3229C12.3047 12.0494 12.4583 11.6785 12.4583 11.2917C12.4583 11.2509 12.4583 11.2159 12.4583 11.1809C12.68 11.3384 12.9658 11.4375 13.275 11.4375C14.08 11.4375 14.7333 10.7842 14.7333 9.97921C14.7333 9.39587 14.3892 8.90004 13.8992 8.66671C14.3892 8.43337 14.7333 7.93171 14.7333 7.35421C14.7333 6.54921 14.08 5.89587 13.275 5.89587C12.9658 5.89587 12.68 5.98921 12.4583 6.15254C12.4583 6.11754 12.4583 6.07671 12.4583 6.04171C12.4583 5.65493 12.3047 5.284 12.0312 5.01051C11.7577 4.73702 11.3868 4.58337 11 4.58337C10.6132 4.58337 10.2423 4.73702 9.9688 5.01051C9.69531 5.284 9.54167 5.65493 9.54167 6.04171C9.54167 6.07671 9.54167 6.11754 9.54167 6.15254C9.32 5.98921 9.03417 5.89587 8.725 5.89587C8.33823 5.89587 7.96729 6.04952 7.6938 6.32301C7.42031 6.5965 7.26667 6.96743 7.26667 7.35421C7.26667 7.93171 7.61083 8.43337 8.10083 8.66671C7.61083 8.90004 7.26667 9.39587 7.26667 9.97921ZM11 16.8334C12.3924 16.8334 13.7277 16.2802 14.7123 15.2957C15.6969 14.3111 16.25 12.9758 16.25 11.5834C13.3333 11.5834 11 13.9167 11 16.8334Z" fill="currentColor"/></svg>
                              </div>
                              <div class="_icon-4 hs-press" @click="bellSign.icon = 'icon_4'" :class="{ 'is-selected': bellSign.icon === 'icon_4' }">
                                  <svg viewBox="0 0 22 22" fill="none" xmlns="http://www.w3.org/2000/svg"><rect width="22" height="22" rx="2" fill="white" fill-opacity="0.05"/><path d="M15.6668 5.16663H6.3335V6.33329L9.72266 8.87663C7.58183 9.58246 6.41516 11.8925 7.121 14.0333C7.82683 16.1741 10.1252 17.3408 12.2777 16.635C14.4185 15.9291 15.5852 13.625 14.8793 11.4783C14.471 10.2475 13.5085 9.27913 12.2777 8.87663L15.6668 6.33329V5.16663ZM12.7152 15.375L11.0002 14.3716L9.28516 15.375L9.74016 13.4325L8.22933 12.1258L10.2185 11.9566L11.0002 10.125L11.7818 11.9566L13.771 12.1258L12.2602 13.4325L12.7152 15.375Z" fill="currentColor"/></svg>
                              </div>
                              <div class="_icon-5 hs-press" @click="bellSign.icon = 'icon_5'" :class="{ 'is-selected': bellSign.icon === 'icon_5' }">
                                  <svg viewBox="0 0 22 22" fill="none" xmlns="http://www.w3.org/2000/svg"><rect width="22" height="22" rx="2" fill="white" fill-opacity="0.05"/><path d="M11 5.75V11.9042C10.6558 11.7058 10.2592 11.5833 9.83333 11.5833C8.54417 11.5833 7.5 12.6275 7.5 13.9167C7.5 15.2058 8.54417 16.25 9.83333 16.25C11.1225 16.25 12.1667 15.2058 12.1667 13.9167V8.08333H14.5V5.75H11Z" fill="currentColor"/></svg>
                              </div>
                              <div class="_icon-6 hs-press" @click="bellSign.icon = 'icon_6'" :class="{ 'is-selected': bellSign.icon === 'icon_6' }">
                                  <svg viewBox="0 0 22 22" fill="none" xmlns="http://www.w3.org/2000/svg"><rect width="22" height="22" rx="2" fill="white" fill-opacity="0.05"/><path d="M10.9998 9.24996C11.9273 13.6891 9.83317 16.8333 9.83317 16.8333H11.5832C12.6798 13.45 12.1665 11.0525 11.8748 9.83329L10.9998 9.24996ZM13.1348 8.17663C13.234 8.29913 13.3332 8.42746 13.409 8.56163C14.4065 10.1425 14.2082 12.1375 13.0415 13.485C13.5315 12.2891 13.4615 10.8775 12.7207 9.69913C12.674 9.62329 12.6215 9.55913 12.5748 9.48913C12.2307 9.00496 11.7932 8.61996 11.3148 8.33413C9.63484 8.87079 8.4215 10.44 8.4215 12.295C8.4215 12.7266 8.48567 13.1408 8.60234 13.5258C8.11234 12.8433 7.8265 12.0091 7.8265 11.1108C7.8265 9.73996 8.4915 8.52663 9.51234 7.76829C8.6665 7.70413 7.76817 7.89079 6.9865 8.37496C6.62484 8.61413 6.30984 8.88829 6.0415 9.19746C6.36234 8.42163 6.9165 7.72746 7.67484 7.24913C8.54984 6.70079 9.5415 6.51996 10.4982 6.65996C10.259 6.33329 9.96734 6.02413 9.61734 5.74996C9.279 5.50496 8.9115 5.30663 8.5265 5.16663C9.3665 5.18996 10.2065 5.45829 10.924 6.00079C11.2915 6.27496 11.5832 6.60746 11.8165 6.95746C11.8748 6.95746 11.9273 6.95163 11.9857 6.95163C13.8523 6.95163 15.4332 8.18246 15.9582 9.87996C15.3048 8.95829 14.2957 8.33413 13.1348 8.17663Z" fill="currentColor"/></svg>
                              </div>
                              <div class="_icon-7 hs-press" @click="bellSign.icon = 'icon_7'" :class="{ 'is-selected': bellSign.icon === 'icon_7' }">
                                  <svg viewBox="0 0 22 22" fill="none" xmlns="http://www.w3.org/2000/svg"><rect width="22" height="22" rx="2" fill="white" fill-opacity="0.05"/><path d="M12.4757 4.84583L11.8457 5.47583L12.779 6.40916C12.9073 6.55499 12.9715 6.72416 12.9715 6.91666C12.9715 7.10916 12.9073 7.28999 12.779 7.41832L10.7082 9.52416L11.2915 10.1542L13.409 8.04833C13.7182 7.70416 13.8698 7.32499 13.8698 6.91666C13.8698 6.50833 13.7182 6.12333 13.409 5.77916L12.4757 4.84583ZM10.154 6.02416L9.524 6.65416L9.87984 6.98083C10.0082 7.10916 10.0723 7.28416 10.0723 7.49999C10.0723 7.71583 10.0082 7.89082 9.87984 8.01916L9.524 8.34583L10.154 8.97582L10.4807 8.61999C10.7898 8.27583 10.9473 7.90249 10.9473 7.49999C10.9473 7.07999 10.7898 6.70083 10.4807 6.35083L10.154 6.02416ZM16.2498 6.95166C15.8473 6.95166 15.474 7.10916 15.1298 7.41832L11.8457 10.7083L12.4757 11.2917L15.7307 8.04833C15.8765 7.90249 16.0515 7.82666 16.2498 7.82666C16.4482 7.82666 16.6232 7.90249 16.769 8.04833L17.1248 8.40416L17.7257 7.77416L17.399 7.41832C17.0548 7.10916 16.6698 6.95166 16.2498 6.95166ZM8.08317 8.66666L5.1665 16.8333L13.3332 13.9167L8.08317 8.66666ZM15.0832 10.4517C14.6748 10.4517 14.3015 10.6092 13.9515 10.9183L13.024 11.8458L13.654 12.4758L14.5815 11.5483C14.7273 11.4025 14.8907 11.3267 15.0832 11.3267C15.2757 11.3267 15.4507 11.4025 15.5965 11.5483L16.5415 12.4758L17.154 11.875L16.2207 10.9183C15.8765 10.6092 15.4915 10.4517 15.0832 10.4517Z" fill="currentColor"/></svg>
                              </div>
                              <div class="_icon-8 hs-press" @click="bellSign.icon = 'icon_8'" :class="{ 'is-selected': bellSign.icon === 'icon_8' }">
                                  <svg viewBox="0 0 22 22" fill="none" xmlns="http://www.w3.org/2000/svg"><rect width="22" height="22" rx="2" fill="white" fill-opacity="0.05"/><path d="M16.8335 12.1666H16.2502C16.2502 9.90913 14.4243 8.08329 12.1668 8.08329H11.5835V7.34246C11.9335 7.14413 12.1668 6.76496 12.1668 6.33329C12.1668 5.69163 11.6477 5.16663 11.0002 5.16663C10.3527 5.16663 9.8335 5.69163 9.8335 6.33329C9.8335 6.76496 10.0668 7.14413 10.4168 7.34246V8.08329H9.8335C7.576 8.08329 5.75016 9.90913 5.75016 12.1666H5.16683C4.846 12.1666 4.5835 12.4291 4.5835 12.75V14.5C4.5835 14.8208 4.846 15.0833 5.16683 15.0833H5.75016V15.6666C5.75016 16.3141 6.27516 16.8333 6.91683 16.8333H15.0835C15.731 16.8333 16.2502 16.3141 16.2502 15.6666V15.0833H16.8335C17.1543 15.0833 17.4168 14.8208 17.4168 14.5V12.75C17.4168 12.4291 17.1543 12.1666 16.8335 12.1666ZM9.711 13.625C9.4835 13.1116 8.976 12.75 8.37516 12.75C7.77433 12.75 7.26683 13.1116 7.03933 13.625C6.9635 13.4441 6.91683 13.2516 6.91683 13.0416C6.91683 12.2366 7.57016 11.5833 8.37516 11.5833C9.18016 11.5833 9.8335 12.2366 9.8335 13.0416C9.8335 13.2516 9.78683 13.4441 9.711 13.625ZM14.961 13.625C14.7335 13.1116 14.2085 12.75 13.6252 12.75C13.0418 12.75 12.5168 13.1116 12.2893 13.625C12.2135 13.4441 12.1668 13.2516 12.1668 13.0416C12.1668 12.2366 12.8202 11.5833 13.6252 11.5833C14.4302 11.5833 15.0835 12.2366 15.0835 13.0416C15.0835 13.2516 15.0368 13.4441 14.961 13.625Z" fill="currentColor"/></svg>
                              </div>
                          </div>
                      </div>
                      <div class="_stroke-2"></div>
                      <div class="_color-choice">
                          <div class="_color-left">
                              <div class="_left-icon">
                                  <div class="_icon-color" :style="{ 'background-color': iconColors[bellSign.colour] }"></div>
                              </div>
                              <div class="_left-text">
                                  <span>{{ $t('settings.colour') }}</span>
                              </div>
                          </div>
                          <div class="_color-right">
                              <div class="_color-1 hs-press" @click="bellSign.colour = 'red'" :class="{ 'is-selected': bellSign.colour === 'red' }">
                                  <div class="_color-1-fill" :style="{ 'background-color': iconColors['red'] }"></div>
                              </div>
                              <div class="_color-2 hs-press" @click="bellSign.colour = 'blue'" :class="{ 'is-selected': bellSign.colour === 'blue' }">
                                  <div class="_color-2-fill" :style="{ 'background-color': iconColors['blue'] }"></div>
                              </div>
                              <div class="_color-3 hs-press" @click="bellSign.colour = 'green'" :class="{ 'is-selected': bellSign.colour === 'green' }">
                                  <div class="_color-3-fill" :style="{ 'background-color': iconColors['green'] }"></div>
                              </div>
                              <div class="_color-4 hs-press" @click="bellSign.colour = 'yellow'" :class="{ 'is-selected': bellSign.colour === 'yellow' }">
                                  <div class="_color-4-fill" :style="{ 'background-color': iconColors['yellow'] }"></div>
                              </div>
                              <div class="_color-5 hs-press" @click="bellSign.colour = 'purple'" :class="{ 'is-selected': bellSign.colour === 'purple' }">
                                  <div class="_color-5-fill" :style="{ 'background-color': iconColors['purple'] }"></div>
                              </div>
                              <div class="_color-6 hs-press" @click="bellSign.colour = 'pink'" :class="{ 'is-selected': bellSign.colour === 'pink' }">
                                  <div class="_color-6-fill" :style="{ 'background-color': iconColors['pink'] }"></div>
                              </div>
                              <div class="_color-7 hs-press" @click="bellSign.colour = 'cyan'" :class="{ 'is-selected': bellSign.colour === 'cyan' }">
                                  <div class="_color-7-fill" :style="{ 'background-color': iconColors['cyan'] }"></div>
                              </div>
                              <div class="_color-8 hs-press" @click="bellSign.colour = 'white'" :class="{ 'is-selected': bellSign.colour === 'white' }">
                                  <div class="_color-8-fill" :style="{ 'background-color': iconColors['white'] }"></div>
                              </div>
                          </div>
                      </div>
                      <div class="_stroke-3"></div>
                  </div>
                  <div class="_save-btn te-btn te-btn--primary te-btn--sm" @click="SetBellSign(bellSign.icon, bellSign.colour)">
                      <span>{{ $t('settings.save') }}</span>
                  </div>
              </div>
              <div class="_contractinfo-ctn">
                  <div class="_contractinfo-header">
                      <div class="_header-left">
                          <div class="_left-icon">
                              <te-icon name="bell" class="hs-icon--tile" />
                          </div>
                          <div class="_left-text">
                              <span>{{ $t('common.information') }}</span>
                          </div>
                      </div>
                      <div class="_header-right">
                          <div class="_right-arrow">
                              <te-icon name="chevron" />
                          </div>
                          <div class="_right-text">
                              <span>{{ $t('settings.manage_details') }}</span>
                          </div>
                      </div>
                  </div>
                  <div class="_contractinfo-stroke"></div>
                  <div class="_contract-inner">
                      <div class="_inner-stroke">
                          <div class="_stroke"></div>
                          <div class="_strokeblur"></div>
                      </div>
                      <div class="_inner-list">
                          <div class="_list-left">
                              <div class="_contract">
                                  <div class="_contract-icon">
                                      <te-icon name="file" class="hs-icon--tile" />
                                  </div>
                                  <div class="_contract-text">
                                      <span>{{ $t('contract.contract_caps') }}</span>
                                  </div>
                              </div>
                              <div class="_kaution" v-if="HasDeposit">
                                  <div class="_kaution-icon">
                                      <te-icon name="card" class="hs-icon--tile" />
                                  </div>
                                  <div class="_kaution-text">
                                      <span>{{ $t('contract.deposit_caps') }}</span>
                                  </div>
                              </div>
                              <div class="_einbehalten" v-if="HasDeposit || HasPurchasePrice">
                                  <div class="_einbehalten-icon">
                                      <te-icon name="cash" class="hs-icon--tile" />
                                  </div>
                                  <div class="_einbehalten-text">
                                      <span>{{ IsBought ? $t('contract.price_caps') : $t('contract.retained_caps') }}</span>
                                  </div>
                              </div>
                              <div class="_mietdauer" v-if="!IsBought">
                                  <div class="_mietdauer-icon">
                                      <te-icon name="clock" class="hs-icon--tile" />
                                  </div>
                                  <div class="_mietdauer-text">
                                      <span>{{ $t('contract.duration_caps') }}</span>
                                  </div>
                              </div>
                              <div class="_mieter">
                                  <div class="_mieter-icon">
                                      <te-icon name="person" class="hs-icon--tile" />
                                  </div>
                                  <div class="_mieter-text">
                                      <span>
                                        {{ IsBought ? $t('contract.owner_caps') : $t('contract.tenant_caps') }}
                                    </span>
                                  </div>
                              </div>

                          </div>
                          <div class="_list-right">
                              <div class="_contract-right"
                                v-if="contractData.type === 'rented'"
                              >
                                  <span>
                                    {{ $t('contract.lease_file', { id: houseData?.house_id }) }}
                                </span>
                              </div>
                              <div class="_contract-right"
                                v-if="contractData.type === 'bought'"
                              >
                                  <span>
                                    {{ $t('contract.purchase_file', { id: houseData?.house_id }) }}
                                </span>
                              </div>
                              <div class="_kaution-right" v-if="HasDeposit">
                                  <div class="_k-e-text te-status"><span class="te-status__dot"></span>
                                      <span>{{ $t('contract.retained') }}</span>
                                  </div>
                              </div>
                              <div class="_einbehalten-right" v-if="HasDeposit || HasPurchasePrice">
                                  <div class="_e-r-icon">
                                      <te-icon name="coin" class="hs-icon--tile" />
                                  </div>
                                  <span class="te-num">{{ formatMoney(contractData.kaution) }}</span>
                              </div>
                              <div class="_mietdauer-right" v-if="!IsBought">
                                  <span>{{ $t('contract.days_until', { days: contractData.remainingDays, date: DayText(contractData.rentEnd) || '-' }) }}</span>
                              </div>
                              <div class="_mieter-right"> 
                                  <span>{{ contractData.ownerName }}</span>
                              </div>
                          </div>
                      </div>
                  </div>
                  <div class="_contract-btn te-btn te-btn--danger te-btn--sm" @click="StopContract">
                      <span>
                        {{ contractData.type === 'rented' ? $t('contract.terminate') : $t('contract.sell_house') }}
                      </span>
                  </div>
              </div>
          </div>
          <div class="_settings-stroke2"></div>
          <div class="_alarm-boxes">
              <div class="_alarmanlage-ctn">
                  <div class="_alarmanlage-header">
                      <div class="_header-left">
                          <div class="_left-icon">
                              <te-icon name="alert" class="hs-icon--tile" />
                          </div>
                          <div class="_left-text">
                              <span>{{ $t('alarm.title') }}</span>
                          </div>
                      </div>
                  </div>
                  <div class="_anlage-info">
                      <div class="_info-text">
                          <span>{{ $t('alarm.hint') }}</span>
                      </div>
                  </div>
                    <div class="_alarm-stages">
                      <div class="_stages-list">
                        <div class="_stage-1" v-for="(stage, idx) in alarmData.stages" :key="idx" :class="{ 'deactivated': alarmData.stage < stage.level }">
                            <div class="_one-left">
                                <div class="_left-circle">
                                </div>
                                <div class="_left-text">
                                    <span>{{ $t('alarm.level', { level: stage.level }) }}</span>
                                </div>
                            </div>
                              <div class="_one-right">
                                  <span>{{ $t('alarm.chance', { chance: stage.dispatch }) }} · {{ formatMoney(stage.price) }}</span>
                              </div>
                        </div>
                      </div>
                      <div class="_upgrade-btn te-btn te-btn--secondary te-btn--sm" @click="UpgradeAlarm(alarmData.stage, alarmData.maxStage)">
                          <span v-if="alarmData.stage < alarmData.maxStage">{{ $t('alarm.upgrade') }}</span>
                          <span v-else>{{ $t('alarm.max') }}</span>
                      </div>
                      <!-- The picture of the cameras at the front door; they are mounted in build mode. -->
                      <div class="_upgrade-btn te-btn te-btn--secondary te-btn--sm" @click="OpenCameras">
                          <span>{{ $t('alarm.cameras') }}</span>
                      </div>
                    </div>
              </div>
              <div class="_log-ctn" v-if="houseData.isOwner">
                  <div class="_log-header">
                      <div class="_header-left">
                          <div class="_left-icon">
                              <te-icon name="receipt" class="hs-icon--tile" />
                          </div>
                          <div class="_left-text">
                              <span>{{ $t('log.title') }}</span>
                          </div>
                      </div>
                      <div class="_header-right">
                          <select class="hs-select" v-model="logFilter">
                              <option value="">{{ $t('log.all') }}</option>
                              <option v-for="kind in logData.kinds" :key="kind.kind" :value="kind.kind">{{ kind.label }}</option>
                          </select>
                      </div>
                  </div>
                  <div class="_log-list">
                      <div class="_log-empty" v-if="logData.loading">
                          <div class="_info-text">
                              <span>{{ $t('log.loading') }}</span>
                          </div>
                      </div>
                      <div class="_log-empty" v-else-if="!FilteredLog.length">
                          <div class="_info-text">
                              <span v-if="logFilter">{{ $t('log.none_kind', { days: logData.days }) }}</span>
                              <span v-else>{{ $t('log.none', { days: logData.days }) }}</span>
                          </div>
                      </div>
                      <div class="_log-item"
                          v-for="(entry, index) in FilteredLog"
                          :key="index"
                          :class="{ '_log-alert': entry.kind === 'robbery' || entry.kind === 'alarm' }"
                      >
                          <div class="_item-left">
                              <div class="_left-stroke">
                                  <div class="_stroke"></div>
                                  <div class="_strokeblur"></div>
                              </div>
                              <div class="_left-text">
                                  <h1>{{ LogLabels[entry.kind] || entry.kind }}</h1>
                                  <span>{{ entry.text }}</span>
                              </div>
                          </div>
                          <div class="_item-right">
                              <div class="_right-stroke"></div>
                              <div class="_right-date">
                                  <span class="te-num">{{ formatLogTime(entry.time) }}</span>
                              </div>
                          </div>
                      </div>
                  </div>
              </div>
          </div>
      </div> 

      <!-- Agent Page -->
      <div class="_agent-ctn" v-show="currentPage === 'agentmenu'">
          <div class="_agent-header">
              <div class="_header-icon">
                  <te-icon name="gear" class="hs-icon--tile" />
              </div>
              <div class="_header-text">
                  <span>{{ $t('agent.title') }}</span>
              </div>
          </div>
          <div class="_agent-dashboard" data-te-mesh data-mesh-density="2">
              <div class="_dash-card">
                  <h1>{{ $t('agent.provision') }}</h1>
                  <span class="_dash-good te-num">{{ formatMoney(agentDashboard.myProvision) }}</span>
              </div>
              <div class="_dash-card">
                  <h1>{{ $t('agent.deals') }}</h1>
                  <span class="te-num">{{ agentDashboard.myDealCount }}</span>
              </div>
              <div class="_dash-card">
                  <h1>{{ $t('agent.active') }}</h1>
                  <span class="te-num">{{ agentDashboard.activeRentals }}</span>
              </div>
              <div class="_dash-card">
                  <h1>{{ $t('agent.overdue') }}</h1>
                  <span class="te-num" :class="agentDashboard.overdueRentals > 0 ? '_dash-bad' : '_dash-good'">{{ agentDashboard.overdueRentals }}</span>
              </div>
              <div class="_dash-card">
                  <h1>{{ $t('agent.income') }}</h1>
                  <span class="te-num">{{ formatMoney(agentDashboard.cycleIncome) }}</span>
              </div>
          </div>
          <div class="_agentmain">
              <div class="_left-boxes">
                  <div class="_rented-ctn">
                      <div class="_rented-header">
                          <div class="_header-left">
                              <div class="_left-icon">
                                  <te-icon name="house" class="hs-icon--tile" />
                              </div>
                              <div class="_left-text">
                                  <span>{{ $t('agent.rented') }}</span>
                              </div>
                          </div>
                          <div class="_header-right te-field hs-field--sm">
                              <div class="_right-icon">
                                  <te-icon name="chevron" />
                              </div>
                              <div class="_right-text">
                                  <input type="text" class="_search-input" :placeholder="$t('agent.search')" v-model="rentedSearch" />
                              </div>
                          </div>
                      </div>
                      <div class="_rented-stroke"></div>
                        <div class="_rented-list">
                            <div class="_rented-item" v-for="(house, index) in SortedSold" :key="index">
                                <div class="_item-left">
                                    <div class="_left-stroke">
                                        <div class="_stroke"></div>
                                        <div class="_strokeblur"></div>
                                    </div>
                                    <div class="_left-icon">
                                        <te-icon name="house" class="hs-icon--tile-lg" />
                                    </div>
                                    <div class="_left-text">
                                        <h1>{{ house.name }}</h1>
                                        <span>{{ house.label }}</span>
                                        <span v-if="house.type === 'rented'" class="_rented-status" :class="house.isOverdue ? '_status-overdue' : '_status-paid'">
                                            {{ house.isOverdue ? $t('common.overdue') : $t('common.paid') }} · {{ $t('common.days', { count: house.remainingDays }) }}
                                        </span>
                                        <span v-else class="_rented-status">{{ $t('agent.bought') }}</span>
                                        <span class="_contract-agent">{{ $t('agent.agent_name', { name: house.sellerName || $t('common.unknown') }) }}</span>
                                    </div>
                                </div>
                                <div class="_item-right">
                                    <button type="button" class="hs-rowbtn te-btn te-btn--secondary te-btn--icon"
                                        :title="$t('rental.manage')" :aria-label="$t('rental.manage')"
                                        @click="SelectObject(house, 'manage')"
                                    >
                                        <te-icon name="more" />
                                    </button>
                                </div>
                            </div>
                        </div>
                  </div>
                  <div class="_vertrag-ctn">
                      <div class="_vertrag-header">
                          <div class="_header-left">
                              <div class="_left-icon">
                                  <te-icon name="file" class="hs-icon--tile" />
                              </div>
                              <div class="_left-text">
                                  <span>{{ $t('agent.history') }}</span>
                              </div>
                          </div>
                          <div class="_header-right te-field hs-field--sm">
                              <div class="_right-icon">
                                  <te-icon name="chevron" />
                              </div>
                              <div class="_right-text">
                                  <input type="text" class="_search-input" :placeholder="$t('agent.search')" v-model="vertragSearch" />
                              </div>
                          </div>
                      </div>
                      <div class="_vertrag-stroke"></div>
                        <div class="_vertrag-list">
                            <div class="_vertrag-item"
                                v-for="(contract, index) in SortedContracts" :key="index"
                            >
                              <div class="_item-left" @click="ShowContract(contract.id)">
                                  <div class="_left-stroke">
                                      <div class="_stroke"></div>
                                      <div class="_strokeblur"></div>
                                  </div>
                                  <div class="_left-icon">
                                      <te-icon name="file" class="hs-icon--tile-lg" />
                                  </div>
                                  <div class="_left-text">
                                      <h1>{{ $t('agent.tenant', { name: contract.name }) }}</h1>
                                      <span>{{ $t('agent.signature_file', { name: contract.name }) }}</span>
                                      <span class="_contract-agent">{{ $t('agent.agent_name', { name: contract.sellerName || $t('common.unknown') }) }}</span>
                                  </div>
                              </div>
                              <div class="_item-right">
                                  <div class="_right-stroke"></div>
                                  <div class="_right-date">
                                      <span class="te-num">{{ DayText(contract.date) }}</span>
                                  </div>
                                  <button type="button" class="hs-rowbtn te-btn te-btn--secondary te-btn--icon"
                                      :title="$t('agent.open_contract')" :aria-label="$t('agent.open_contract')"
                                      @click="ShowContract(contract.id)"
                                  >
                                      <te-icon name="more" />
                                  </button>
                              </div>
                            </div>
                        </div>
                  </div>
              </div>
              <div class="_right-boxes">
                      <div class="_readyobj-header">
                          <div class="_header-left">
                              <div class="_left-icon">
                                  <te-icon name="house" class="hs-icon--tile" />
                              </div>
                              <div class="_left-text">
                                  <span>{{ $t('agent.available') }}</span>
                              </div>
                          </div>
                          <div class="_header-right te-field hs-field--sm">
                              <div class="_right-icon">
                                  <te-icon name="chevron" />
                              </div>
                              <div class="_right-text">
                                  <input type="text" class="_search-input" :placeholder="$t('agent.search')" v-model="availableSearch" />
                              </div>
                          </div>
                      </div>
                      <div class="_readyobj-stroke"></div>
                        <div class="_readyobj-list">
                            <div class="_readyobj-item" v-for="(houseSold, index) in SortedAvailable" :key="index">
                              <div class="_item-image">
                                  <img :src="HouseImage(houseSold)" alt="" @error="$set(houseSold, 'imageFailed', true)">
                              </div>
                              <div class="_item-info">
                                  <div class="_info-left">
                                      <div class="_left-stroke">
                                          <div class="_stroke"></div>
                                          <div class="_strokeblur"></div>
                                      </div>
                                      <div class="_left-icon">
                                          <te-icon name="house" class="hs-icon--tile-lg" />
                                      </div>
                                      <div class="_left-text">
                                          <h1>{{ $t('agent.free') }}</h1>
                                          <span>{{ houseSold.label }}</span>
                                      </div>
                                  </div>
                                  <div class="_info-right">
                                      <button type="button" class="hs-rowbtn te-btn te-btn--secondary te-btn--icon"
                                          :title="$t('rental.details')" :aria-label="$t('rental.details')"
                                          @click="ShowObjectOptions(houseSold)"
                                      >
                                          <te-icon name="more" />
                                      </button>
                                  </div>
                              </div>
                              <div class="_info-stroke"></div>
                              <div class="_info-checkboxes">
                                  <div class="_rental-box">
                                      <div class="_rental-check">
                                            <input 
                                                type="checkbox" 
                                                :checked="houseSold.selectedType === 'rented'" 
                                                @change="ToggleSelectAgent(houseSold, 'rented', $event.target.checked)"
                                            >
                                      </div>
                                      <div class="_rental-text">
                                          <span>{{ $t('agent.renting') }}</span>
                                      </div>
                                  </div>
                                    <div class="_sell-box">
                                            <div class="_sell-check">
                                                    <input 
                                                        type="checkbox" 
                                                        :checked="houseSold.selectedType === 'bought'" 
                                                        @change="ToggleSelectAgent(houseSold, 'bought', $event.target.checked)"
                                                    >
                                            </div>
                                            <div class="_sell-text">
                                                <span>{{ $t('agent.selling') }}</span>
                                            </div>
                                    </div>
                              </div>
                              <div class="_rent-btn te-btn te-btn--secondary te-btn--sm" @click="SelectObject(houseSold, 'buy')">
                                    <span v-if="houseSold.selectedType === 'bought'">{{ $t('agent.sell_object') }}</span>
                                    <span v-else>{{ $t('agent.rent_object') }}</span>
                              </div>
                            </div>
                      </div>
                  </div>
              </div>
          </div> 

      <!-- Popup Manage -->

      <div class="_popup-manage te-scrim hs-scrim" v-show="currentPopUp === 'memberManage'">
          <div class="_manage-inner te-modal hs-modal">
              <div class="_manage-header">
                  <div class="_header-left">
                      <div class="_left-icon">
                          <te-icon name="person" class="hs-icon--tile-lg" />
                      </div>
                      <div class="_left-text">
                          <span>{{ selectedMember ? selectedMember.name : $t('common.unknown') }}</span>
                      </div>
                  </div>
                  <div class="_header-right te-btn te-btn--ghost te-btn--sm" @click="ClosePopUp">
                      <span>{{ $t('key.esc') }}</span>
                  </div>
              </div>
              <div class="_manage-text">
                  <div class="_text-circle">
                      <te-icon name="dot" />
                  </div>
                  <div class="_text-span">
                      <span>{{ $t('member.manage_sub') }}</span>
                  </div>
              </div>
              <div class="_manage-stroke"></div>
              <div class="_manage-list">
                  <div class="_list-stroke">
                      <div class="_stroke"></div>
                      <div class="_strokeblur"></div>
                  </div>
                  <div class="_list-inner">
                      <div class="_inner-left">
                          <div class="_rang">
                              <div class="_rang-icon">
                                  <te-icon name="shield" class="hs-icon--tile" />
                              </div>
                              <div class="_rang-text">
                                  <span>{{ $t('member.rank') }}</span>
                              </div>
                          </div>
                          <div class="_beigetreten">
                              <div class="_beigetreten-icon">
                                  <te-icon name="clock" class="hs-icon--tile" />
                              </div>
                              <div class="_beigetreten-text">
                                  <span>{{ $t('member.joined') }}</span>
                              </div>
                          </div>
                          <div class="_rechte">
                              <div class="_rechte-icon">
                                  <te-icon name="key" class="hs-icon--tile" />
                              </div>
                              <div class="_rechte-text">
                                  <span>{{ $t('member.rights') }}</span>
                              </div>
                          </div>
                          <div class="_status">
                              <div class="_status-icon">
                                  <te-icon name="dot" class="hs-icon--tile" />
                              </div>
                              <div class="_status-text">
                                  <span>{{ $t('common.status_caps') }}</span>
                              </div>
                          </div>
                      </div>
                      <div class="_inner-right">
                          <div class="_rang-text">
                              <span>{{ selectedMember ? GetRankLabel(selectedMember.keyType) : $t('common.unknown') }}</span>
                          </div>
                          <div class="_beigetreten-text te-plate">
                              <span class="te-num">{{ selectedMember ? DayText(selectedMember.date) : $t('common.unknown') }}</span>
                          </div>
                          <div class="_rechte-text">
                              <div class="_text-span">
                                  <span>{{ selectedMember ? RightsSummary(selectedMember) : $t('common.unknown') }}</span>
                              </div>
                          </div>
                          <div class="_status-text te-status" :class="{ 'online' : selectedMember && selectedMember.status === 'Online' }"><span class="te-status__dot"></span>
                              <span>{{ selectedMember ? StatusLabel(selectedMember.status) : $t('common.unknown') }}</span>
                          </div>
                      </div>
                  </div>
              </div>
              <div class="_manage-stroke"></div>
              <!-- Every right on its own. The owner may do everything, so nothing is up for choice there. -->
              <div class="hs-rights" v-if="selectedMember && selectedMember.keyType !== 'owner'">
                  <label class="hs-right" v-for="right in keyRights" :key="right.name" :class="{ 'is-locked': RightLocked(right) }">
                      <div class="_key-checkbox">
                          <input type="checkbox" :checked="selectedRights[right.name] === true" :disabled="RightLocked(right)" @change="$set(selectedRights, right.name, $event.target.checked)">
                      </div>
                      <div class="hs-right__text">
                          <span class="hs-right__label">{{ right.label }}</span>
                          <span class="hs-right__hint">{{ RightLocked(right) ? $t('member.owner_only') : right.hint }}</span>
                      </div>
                  </label>
              </div>
              <div class="_rechte-stroke"></div>
              <div class="_popup-btns">
                  <div class="_save-btn te-btn te-btn--primary te-btn--sm" v-if="selectedMember && selectedMember.keyType !== 'owner'" @click="UpdateMemberKey(selectedMember)">
                      <span>{{ $t('member.save') }}</span>
                  </div>
                  <div class="_remove-member te-btn te-btn--danger te-btn--sm" v-if="selectedMember && selectedMember.keyType !== 'owner'" @click="RemoveMember(selectedMember)">
                      <span>{{ $t('member.remove') }}</span>
                  </div>
              </div>
          </div>
      </div>

      <!-- Popup Rental -->
    <div class="_popup-rental te-scrim hs-scrim" v-show="currentPopUp === 'rental'">
        <div class="_rental-inner te-modal hs-modal" v-if="rentalData && rentalData.house !== null">
            <div class="_rental-header">
                <div class="_header-left">
                    <div class="_left-icon">
                        <te-icon name="brief" class="hs-icon--tile-lg" />
                    </div>
                    <div class="_left-text">
                        <span>
                            {{
                                rentalData.type === 'market' ? $t('rental.details') :
                                rentalData.house.selectedType === 'rented' ? $t('rental.renting') :
                                rentalData.house.selectedType === 'bought' ? $t('rental.selling') : $t('rental.manage')
                            }}
                        </span>
                    </div>
                </div>
                <div class="_header-right te-btn te-btn--ghost te-btn--sm" @click="ClosePopUp">
                    <span>{{ $t('key.esc') }}</span>
                </div>
            </div>
            <div class="_rental-text">
                <div class="_text-circle">
                    <te-icon name="dot" />
                </div>
                <div class="_text-span"
                    v-if="rentalData.house.selectedType === 'rented'"
                >
                    <span>{{ $t('rental.check_rent') }}</span>
                </div>
                <div class="_text-span">
                    <span>
                        {{ 
                            rentalData.house.selectedType === 'rented' ? $t('rental.check_rent') :
                            rentalData.house.selectedType === 'bought' ? $t('rental.check_sale') : $t('rental.check_manage')
                        }}
                    </span>
                </div>
            </div>
            <div class="_rental-stroke"></div>
            <div class="_rental-list">
                <div class="_list-stroke">
                    <div class="_stroke"></div>
                    <div class="_strokeblur"></div>
                </div>
                <div class="_list-inner">
                    <div class="_inner-left">
                        <div class="_person">
                            <div class="_person-icon">
                                <te-icon name="person" class="hs-icon--tile" />
                            </div>
                            <div class="_person-text">
                                <span>{{ $t('rental.person') }}</span>
                            </div>
                        </div>
                        <div class="_standort">
                            <div class="_standort-icon">
                                <te-icon name="pin" class="hs-icon--tile" />
                            </div>
                            <div class="_standort-text">
                                <span>{{ $t('rental.furnishing') }}</span>
                            </div>
                        </div>
                        <div class="_uhrzeit">
                            <div class="_uhrzeit-icon">
                                <te-icon name="clock" class="hs-icon--tile" />
                            </div>
                            <div class="_uhrzeit-text">
                                <span>{{ $t('common.date_caps') }}</span>
                            </div>
                        </div>
                        <div class="_objekt">
                            <div class="_objekt-icon">
                                <te-icon name="house" class="hs-icon--tile" />
                            </div>
                            <div class="_objekt-text">
                                <span>{{ $t('rental.object') }}</span>
                            </div>
                        </div>
                        <div class="_risiko">
                            <div class="_risiko-icon">
                                <te-icon name="alert" class="hs-icon--tile" />
                            </div>
                            <div class="_risiko-text">
                                <span>{{ $t('rental.risk') }}</span>
                            </div>
                        </div>
                    </div>
                    <div class="_inner-right">
                        <div class="_person-text">
                            <span>{{ rentalData.type === 'manage' ? (rentalData.house.name || $t('common.unknown')) : (rentalData.id ? '#' + rentalData.id : $t('rental.person_none')) }}</span>
                        </div>
                        <div class="_input-text te-field hs-field--sm">
                            <input
                                type="text"
                                :placeholder="rentalData.type === 'manage' ? rentalData.house.name : $t('rental.enter_id')"
                                v-model="rentalData.id"
                                :disabled="rentalData.type === 'manage'"
                            />
                        </div>
                        <div class="_standort-text">
                            <span>
                                {{ InteriorLabel(rentalData.house) }}<template v-if="rentalData.type === 'manage'"> · {{ $t('alarm.title') }} {{ rentalData.house.alarm || 0 }}/{{ rentalData.house.alarmMax || 0 }} · {{ $t('rental.storage') }} {{ rentalData.house.slots || 0 }}/{{ rentalData.house.maxSlots || 0 }}</template>
                            </span>
                        </div>
                        <div class="_uhrzeit-text te-plate">
                            <span class="te-num">
                                {{ 
                                    rentalData.type === 'manage' ? DayText(rentalData.house.date) : GetCurrentDate()
                                }}
                            </span>
                        </div>
                        <div class="_objekt-text">
                            <div class="_text-span">
                                <span>{{ rentalData.house.label }}{{ rentalData.house.type === 'rented' ? ' · ' + $t('rental.rent') : rentalData.house.type === 'bought' ? ' · ' + $t('rental.purchase') : '' }}</span>
                            </div>
                        </div>
                        <div 
                            class="_risiko-text te-status" 
                            :class="{ 'medium te-status--warn': rentalData.house.risk === 'medium', 'high te-status--alert': rentalData.house.risk === 'high' }"
                        ><span class="te-status__dot"></span>
                            <span>
                                {{ 
                                    rentalData.house.risk === 'low' ? $t('risk.low') : 
                                    rentalData.house.risk === 'medium' ? $t('risk.medium') : 
                                    rentalData.house.risk === 'high' ? $t('risk.high') : $t('common.unknown') 
                                }}
                            </span>
                        </div>
                    </div>
                </div>
            </div>
            <div class="_rental-stroke"></div>
            <div class="_popup-btns">
                <div class="_viewing-row" v-if="rentalData.type === 'market'">
                    <span>{{ $t('rental.viewing_minutes') }}</span>
                    <input class="hs-input" type="number" min="1" max="15" step="1" :placeholder="$t('rental.minutes')" v-model.number="viewingMinutes" />
                </div>
                <label class="_viewing-row _viewing-join" v-if="rentalData.type === 'market'">
                    <span>{{ $t('rental.join') }}</span>
                    <span class="_join-check">
                        <input type="checkbox" v-model="viewingJoin" />
                    </span>
                </label>
                <div class="_save-btn te-btn te-btn--primary te-btn--sm"
                    v-if="rentalData.type === 'market'" @click="StartViewing()"
                >
                    <span>
                        {{ $t('rental.offer_viewing') }}
                    </span>
                </div>
                <div class="_save-btn te-btn te-btn--secondary te-btn--sm"
                    v-if="rentalData.type === 'market' || rentalData.type === 'manage'" @click="ChangeInterior()"
                >
                    <span>
                        {{ $t('rental.change_interior') }}
                    </span>
                </div>
                <div class="_save-btn te-btn te-btn--danger te-btn--sm"
                    v-if="rentalData.type === 'market'" @click="RemoveObject(rentalData.house)"
                >
                    <span>
                        {{ $t('rental.remove_market') }}
                    </span>
                </div>
                <div class="_save-btn te-btn te-btn--sm"
                    v-else-if="rentalData.house.selectedType === 'rented' || rentalData.house.selectedType === 'bought'" :class="rentalData.type === 'manage' ? 'te-btn--secondary' : 'te-btn--primary'" @click="CreateRental(rentalData.house)"
                >
                    <span>
                        {{
                            rentalData.house.selectedType === 'rented' ? $t('rental.create_lease') :
                            rentalData.house.selectedType === 'bought' ? $t('rental.create_purchase') : $t('rental.invalid')
                        }}
                    </span>
                </div>
                <div class="_save-btn te-btn te-btn--danger te-btn--sm"
                    v-else @click="DeleteRental(rentalData.house)"
                >
                    <span>
                        {{ $t('member.remove') }}
                    </span>
                </div>
                <div class="_viewing-row" v-if="rentalData.type === 'manage' && rentalData.house.type === 'rented'">
                    <span>{{ $t('rental.extend_by', { days: rentalData.house.remainingDays || 0 }) }}</span>
                    <input class="hs-input" type="number" min="1" max="365" step="1" :placeholder="$t('rental.days_placeholder')" v-model.number="extendDays" />
                </div>
                <div class="_save-btn te-btn te-btn--primary te-btn--sm"
                    v-if="rentalData.type === 'manage' && rentalData.house.type === 'rented'" @click="ExtendRental()"
                >
                    <span>
                        {{ $t('rental.extend') }}
                    </span>
                </div>
            </div>
        </div>
    </div>

      <!-- Popup Access -->

      <div class="_popup-access te-scrim hs-scrim" v-show="currentPopUp === 'memberInvite'">
          <div class="_access-inner te-modal hs-modal">
              <div class="_access-header">
                  <div class="_header-left">
                      <div class="_left-icon">
                          <te-icon name="key" class="hs-icon--tile-lg" />
                      </div>
                      <div class="_left-text">
                          <span>{{ $t('house.title') }}</span>
                      </div>
                  </div>
                  <div class="_header-right te-btn te-btn--ghost te-btn--sm" @click="ClosePopUp">
                      <span>{{ $t('key.esc') }}</span>
                  </div>
              </div>
              <div class="_access-text">
                  <div class="_text-circle">
                      <te-icon name="dot" />
                  </div>
                  <div class="_text-span">
                      <span>{{ $t('access.sub') }}</span>
                  </div>
              </div>
              <div class="_access-stroke"></div>
              <div class="_access-list">
                  <div class="_access-playername te-field hs-field--row">
                      <div class="_playername-left">
                          <div class="_left-stroke">
                              <div class="_stroke"></div>
                              <div class="_strokeblur"></div>
                          </div>
                          <div class="_left-icon">
                              <te-icon name="person" class="hs-icon--tile-lg" />
                          </div>
                          <div class="_left-search">
                              <input type="text" :placeholder="$t('access.player_id')" v-model="memberInvite.id">
                          </div>
                      </div>
                        <div class="_playername-right hs-press">
                            <!-- check -->
                            <te-icon v-if="memberInvite && memberInvite.id" name="check" />
                            <!-- cross-->
                            <te-icon v-else name="close" />
                        </div>
                  </div>
                  <!-- The key opens the door; whatever else it may do is offered here one by one. -->
                  <div class="hs-rights">
                      <label class="hs-right" v-for="right in keyRights" :key="right.name" :class="{ 'is-locked': RightLocked(right) }">
                          <div class="_key-checkbox">
                              <input type="checkbox" :checked="memberInvite.rights[right.name] === true" :disabled="RightLocked(right)" @change="$set(memberInvite.rights, right.name, $event.target.checked)">
                          </div>
                          <div class="hs-right__text">
                              <span class="hs-right__label">{{ right.label }}</span>
                              <span class="hs-right__hint">{{ RightLocked(right) ? $t('member.owner_only') : right.hint }}</span>
                          </div>
                      </label>
                  </div>
              </div>
              <div class="_access-stroke"></div>
              <div class="_access-btn te-btn te-btn--primary te-btn--sm" @click="AddKeyAccess(memberInvite.id)">
                  <span>{{ $t('access.add') }}</span>
              </div>
          </div>
      </div>

      <!-- Popup Alarm -->

  </div>

  <!-- Contract Page -->

    <div class="_contract-ctn te-panel hs-panel" v-else-if="screen.contract">
      <div class="_header te-masthead hs-masthead">
          <span class="te-masthead__scale" aria-hidden="true"></span>
          <div class="_left-header">
              <div class="_scriptinfo">
                  <div class="_info-title">
                      <div class="_title-icon">
                          <te-icon name="key" />
                      </div>
                      <div class="_title-text">
                          <span>{{ $t('contract.heading_caps') }}</span>
                      </div>
                  </div>
                  <div class="_info-sub">
                      <span>{{ $t('contract.page_sub') }}</span>
                  </div>
              </div>
          </div>
          <div class="_right-header" @click="CloseContract">
              <div class="_close-btn te-btn te-btn--ghost te-btn--icon" role="button" :aria-label="$t('common.close')">
                  <te-icon name="close" class="hs-icon--inset" />
              </div>
          </div>
      </div>
      <div class="_contract-agent" v-if="rentalData.house && currentContract.contractType === 'agent'">
          <div class="_agent-header">
              <div class="_header-main">
                  <div class="_main-left">
                      <div class="_left-icon">
                          <te-icon name="house" />
                      </div>
                      <div class="_left-text">
                          <h1>{{ $t('contract.title') }}</h1>
                          <span>{{ $t('contract.official') }}</span>
                      </div>
                  </div>
                  <!-- <div class="_main-right">
                      <span>NOT VALID</span>
                  </div> -->
              </div>
              <div class="_header-stroke"></div>
              <div class="_header-numberdate">
                  <div class="_number">
                      <span>{{ $t('contract.doc_number') }} <span class="_doc-number te-num">{{ currentContract.houseid }}</span></span>
                  </div>
                  <div class="_date">
                      <span>{{ $t('contract.date') }} <span class="_date-number te-num">{{ DayText(currentContract.date) }}</span></span>
                  </div>
              </div>
          </div>
          <div class="_agent-stroke"></div>
          <div class="_agent-info">
              <div class="_agent-icon">
                  <te-icon name="house" />
              </div>
              <div class="_agent-text">
                  <span>{{ $t('contract.house_info') }}</span>
              </div>
          </div>
          <div class="_agent-stroke"></div>
          <div class="_agent-nummer-mietdauer">
              <div class="_nummer">
                  <h1>{{ $t('contract.house_number') }}</h1>
                  <span class="te-num">{{ currentContract.houseid }}</span>
              </div>
              <div class="_mietdauer" v-if="rentalData.house.selectedType === 'rented'">
                  <h1>{{ $t('contract.duration') }}</h1>
                  <span v-if="currentContract.looking">{{ ContractDuration }}</span>
                  <div class="_with-unit" v-else>
                      <input type="number" min="1" max="365" step="1" :placeholder="$t('common.enter')" v-model.number="currentContract.duration">
                      <span>{{ $t('contract.days_unit') }}</span>
                  </div>
              </div>
          </div>
          <div class="_agent-stroke"></div>
          <div class="_agent-finanziell-info">
              <div class="_finanz-icon">
                  <te-icon name="cash" />
              </div>
              <div class="_finanz-text">
                  <span>{{ $t('contract.financial') }}</span>
              </div>
          </div>
          <div class="_agent-stroke"></div>
          <div class="_agent-kaution-mietpreis">
              <div class="_kaution">
                  <h1>
                    {{ rentalData.house.selectedType === 'rented' ? $t('contract.deposit') : $t('contract.price') }}
                  </h1>
                  <span class="te-num" v-if="currentContract.looking">{{ formatMoney(currentContract.kaution) }}</span>
                  <input v-else type="number" min="1" max="2000000000" step="1" :placeholder="$t('common.enter')" v-model.number="currentContract.kaution">
              </div>
              <div class="_mietpreis" v-if="rentalData.house.selectedType === 'rented'">
                  <h1>{{ $t('contract.rent') }}</h1>
                  <span class="te-num" v-if="currentContract.looking">{{ formatMoney(currentContract.rentprice) }}</span>
                  <input v-else type="number" min="1" max="2000000000" step="1" :placeholder="$t('common.enter')" v-model.number="currentContract.rentprice">
              </div>
          </div>
          <div class="_agent-stroke"></div>
          <div class="_agent-mieter-name">
              <div class="_mieter-icon">
                  <te-icon name="person" />
              </div>
              <div class="_mieter-text">
                  <span>
                    {{ rentalData.house.selectedType === 'rented' ? $t('contract.tenant_name') : $t('contract.buyer_name') }}
                  </span>
              </div>
          </div>
          <div class="_agent-stroke"></div>
          <div class="_agent-mietname">
              <span>{{ currentContract.buyer }}</span>
          </div>
          <div class="_agent-stroke"></div>
          <div class="_agent-signing">
              <div class="_sign-left">
                  <div class="_sign-buyer">
                      <div class="_buyer-title">
                          <span>{{ $t('contract.signature') }}</span>
                      </div>
                      <div class="_buyer-sign">
                          <span>{{ currentContract.buyer }}</span>
                      </div>
                      <div class="_buyer-stroke"></div>
                  </div>
                  <div class="_sign-markler">
                      <div class="_markler-title">
                          <span>{{ $t('contract.agent') }}</span>
                      </div>
                      <div class="_markler-sign">
                          <span>{{ currentContract.seller }}</span>
                      </div>
                      <div class="_markler-stroke"></div>
                  </div>
              </div>
              <div class="_sign-right">
                  <h1>
                    {{ rentalData.house.selectedType === 'rented' ? $t('contract.tenancy_start') : $t('contract.purchase_date') }}
                  </h1>
                  <span class="te-num">{{ DayText(currentContract.date) }}</span>
              </div>
          </div>
          <div class="_agent-footer">
              <div class="_footer-stroke"></div>
              <div class="_footer-text">
                  <span>{{ rentalData.house.selectedType === 'rented' ? $t('contract.footer_lease') : $t('contract.footer_purchase') }}</span>
              </div>
          </div>
      </div>
      <div class="_agent-btn te-btn te-btn--primary te-btn--sm" @click="FinishRental" v-if="currentContract.looking === false">
          <span>{{ $t('contract.issue') }}</span>
      </div>
    </div>
</div>
</template>

<script>
import { fetchNui, formatMoney as formatAmount, OpenWebsite, GetCurrentDate, formatDay } from "./utils.js";

// Text keys of the ranks a key can have; everything that is not the owner is a resident.
const RANK_LABELS = {
    owner: "member.rank_owner",
    default: "member.rank_resident"
};

// The upkeep state as the page "Upkeep" shows it. plant, defects and power stay null
// when the property does not have the respective item.
function emptyUpkeep() {
    return {
        loaded: false,
        busy: false,
        owner: false,
        condition: 100,
        plant: null,
        defects: null,
        power: null,
    };
}

const PLANT_CHIPS = {
    fresh: { text: "upkeep.plant_fresh", tone: "" },
    thirsty: { text: "upkeep.plant_thirsty", tone: "te-status--warn" },
    wilted: { text: "upkeep.plant_wilted", tone: "te-status--warn" },
    dead: { text: "upkeep.plant_dead", tone: "te-status--alert" },
};

const HOUSE_IMAGE_FALLBACK = "img/housing-preview.svg";

export default {
    name: "HousingSys",
    data() {
        return {
            screen: {
                active: false,
                contract: false,
                test: false,
            },
            currentPage: "mainmenu",
            currentPopUp: "",

            houseData: "",
            streetData: "",
            paymentData: "bank",
            lastPaymentData: [],
            postsData: null,
            ringBellData: [],
            members: null,
            warehouse: {
                slots: {
                    min: 0,
                    current: 0,
                    max: 0
                },
                weights: {
                    warehouse: { min: 0, max: 0 }
                },
                // Which storage the page shows and what there is to know about both.
                overview: { index: 1, placed: [false, false], wardrobe: false, second: false, secondPrice: 0, upgradePrice: 0, mayPlace: false }
            },

            selectedMember: null,
            // The rights a key can get one by one: { name, label, hint, ownerOnly }
            keyRights: [],
            selectedRights: {},

            curramount: 1,

            memberSearch: "",

            rentedSearch: "",
            vertragSearch: "",
            availableSearch: "",

            memberInvite: {
                id: null,
                rights: {},
            },

            bellSign: {
                icon: "icon_1",
                colour: "red",
            },

            alarmData: {
                stage: 0,
                chance: 0,
                maxStage: 3,
                stages: [],
            },

            contractData: {
                type: null,
                kaution: null,
                duration: null,
                ownerName: null,
                nextDue: null,
                isOverdue: false,
                rentEnd: null,
                remainingDays: 0,
            },

            upkeep: emptyUpkeep(),

            logData: {
                loading: false,
                entries: [],
                kinds: [],
                days: 30,
            },
            logFilter: "",

            iconColors: {},

            iconPaths: {
                icon_1: "M10.9998 15.6666L11.4432 13.9166C9.5415 13.7941 7.844 12.9833 7.354 11.9216C7.3015 12.2016 7.22567 12.4583 7.109 12.6508C6.724 13.3333 5.94234 13.3333 5.1665 13.3333C5.80817 13.3333 6.0415 12.4175 6.0415 11.2916C6.0415 10.1658 5.80817 9.24996 5.1665 9.24996C5.94234 9.24996 6.724 9.24996 7.109 9.93246C7.22567 10.125 7.3015 10.3816 7.354 10.6616C7.73317 9.83329 8.85317 9.16246 10.2182 8.85329L9.24984 6.91663C10.4165 6.91663 11.5832 6.91663 12.359 7.30746C13.0182 7.63413 13.3973 8.24079 13.7357 8.88829C15.439 9.29663 16.8332 10.2183 16.8332 11.2916C16.8332 12.3883 15.3748 13.3333 13.6248 13.7183C13.1407 14.36 12.6682 14.955 12.2657 15.2758C11.7757 15.6666 11.3907 15.6666 10.9998 15.6666ZM13.9165 10.4166C13.7618 10.4166 13.6134 10.4781 13.504 10.5875C13.3946 10.6969 13.3332 10.8452 13.3332 11C13.3332 11.1547 13.3946 11.303 13.504 11.4124C13.6134 11.5218 13.7618 11.5833 13.9165 11.5833C14.0712 11.5833 14.2196 11.5218 14.329 11.4124C14.4384 11.303 14.4998 11.1547 14.4998 11C14.4998 10.8452 14.4384 10.6969 14.329 10.5875C14.2196 10.4781 14.0712 10.4166 13.9165 10.4166Z",
                icon_2: "M7.49984 5.75C7.65455 5.75 7.80292 5.81146 7.91232 5.92085C8.02171 6.03025 8.08317 6.17862 8.08317 6.33333V6.84667C8.7015 6.59 9.5415 6.33333 10.4165 6.33333C12.1665 6.33333 12.1665 7.5 13.3332 7.5C15.0832 7.5 15.6665 6.33333 15.6665 6.33333V11C15.6665 11 15.0832 12.1667 13.3332 12.1667C11.5832 12.1667 11.5832 11 10.4165 11C8.6665 11 8.08317 12.1667 8.08317 12.1667V16.25H6.9165V6.33333C6.9165 6.17862 6.97796 6.03025 7.08736 5.92085C7.19675 5.81146 7.34513 5.75 7.49984 5.75Z",
                icon_3: "M5.75 11.5834C5.75 12.9758 6.30312 14.3111 7.28769 15.2957C8.27226 16.2802 9.60761 16.8334 11 16.8334C11 13.9167 8.64917 11.5834 5.75 11.5834ZM11 7.20837C11.3868 7.20837 11.7577 7.36202 12.0312 7.63551C12.3047 7.909 12.4583 8.27993 12.4583 8.66671C12.4583 9.05348 12.3047 9.42441 12.0312 9.6979C11.7577 9.9714 11.3868 10.125 11 10.125C10.6132 10.125 10.2423 9.9714 9.9688 9.6979C9.69531 9.42441 9.54167 9.05348 9.54167 8.66671C9.54167 8.27993 9.69531 7.909 9.9688 7.63551C10.2423 7.36202 10.6132 7.20837 11 7.20837ZM7.26667 9.97921C7.26667 10.366 7.42031 10.7369 7.6938 11.0104C7.96729 11.2839 8.33823 11.4375 8.725 11.4375C9.03417 11.4375 9.32 11.3384 9.54167 11.1809C9.54167 11.2159 9.54167 11.2509 9.54167 11.2917C9.54167 11.6785 9.69531 12.0494 9.9688 12.3229C10.2423 12.5964 10.6132 12.75 11 12.75C11.3868 12.75 11.7577 12.5964 12.0312 12.3229C12.3047 12.0494 12.4583 11.6785 12.4583 11.2917C12.4583 11.2509 12.4583 11.2159 12.4583 11.1809C12.68 11.3384 12.9658 11.4375 13.275 11.4375C14.08 11.4375 14.7333 10.7842 14.7333 9.97921C14.7333 9.39587 14.3892 8.90004 13.8992 8.66671C14.3892 8.43337 14.7333 7.93171 14.7333 7.35421C14.7333 6.54921 14.08 5.89587 13.275 5.89587C12.9658 5.89587 12.68 5.98921 12.4583 6.15254C12.4583 6.11754 12.4583 6.07671 12.4583 6.04171C12.4583 5.65493 12.3047 5.284 12.0312 5.01051C11.7577 4.73702 11.3868 4.58337 11 4.58337C10.6132 4.58337 10.2423 4.73702 9.9688 5.01051C9.69531 5.284 9.54167 5.65493 9.54167 6.04171C9.54167 6.07671 9.54167 6.11754 9.54167 6.15254C9.32 5.98921 9.03417 5.89587 8.725 5.89587C8.33823 5.89587 7.96729 6.04952 7.6938 6.32301C7.42031 6.5965 7.26667 6.96743 7.26667 7.35421C7.26667 7.93171 7.61083 8.43337 8.10083 8.66671C7.61083 8.90004 7.26667 9.39587 7.26667 9.97921ZM11 16.8334C12.3924 16.8334 13.7277 16.2802 14.7123 15.2957C15.6969 14.3111 16.25 12.9758 16.25 11.5834C13.3333 11.5834 11 13.9167 11 16.8334Z",
                icon_4: "M15.6668 5.16663H6.3335V6.33329L9.72266 8.87663C7.58183 9.58246 6.41516 11.8925 7.121 14.0333C7.82683 16.1741 10.1252 17.3408 12.2777 16.635C14.4185 15.9291 15.5852 13.625 14.8793 11.4783C14.471 10.2475 13.5085 9.27913 12.2777 8.87663L15.6668 6.33329V5.16663ZM12.7152 15.375L11.0002 14.3716L9.28516 15.375L9.74016 13.4325L8.22933 12.1258L10.2185 11.9566L11.0002 10.125L11.7818 11.9566L13.771 12.1258L12.2602 13.4325L12.7152 15.375Z",
                icon_5: "M11 5.75V11.9042C10.6558 11.7058 10.2592 11.5833 9.83333 11.5833C8.54417 11.5833 7.5 12.6275 7.5 13.9167C7.5 15.2058 8.54417 16.25 9.83333 16.25C11.1225 16.25 12.1667 15.2058 12.1667 13.9167V8.08333H14.5V5.75H11Z",
                icon_6: "M10.9998 9.24996C11.9273 13.6891 9.83317 16.8333 9.83317 16.8333H11.5832C12.6798 13.45 12.1665 11.0525 11.8748 9.83329L10.9998 9.24996ZM13.1348 8.17663C13.234 8.29913 13.3332 8.42746 13.409 8.56163C14.4065 10.1425 14.2082 12.1375 13.0415 13.485C13.5315 12.2891 13.4615 10.8775 12.7207 9.69913C12.674 9.62329 12.6215 9.55913 12.5748 9.48913C12.2307 9.00496 11.7932 8.61996 11.3148 8.33413C9.63484 8.87079 8.4215 10.44 8.4215 12.295C8.4215 12.7266 8.48567 13.1408 8.60234 13.5258C8.11234 12.8433 7.8265 12.0091 7.8265 11.1108C7.8265 9.73996 8.4915 8.52663 9.51234 7.76829C8.6665 7.70413 7.76817 7.89079 6.9865 8.37496C6.62484 8.61413 6.30984 8.88829 6.0415 9.19746C6.36234 8.42163 6.9165 7.72746 7.67484 7.24913C8.54984 6.70079 9.5415 6.51996 10.4982 6.65996C10.259 6.33329 9.96734 6.02413 9.61734 5.74996C9.279 5.50496 8.9115 5.30663 8.5265 5.16663C9.3665 5.18996 10.2065 5.45829 10.924 6.00079C11.2915 6.27496 11.5832 6.60746 11.8165 6.95746C11.8748 6.95746 11.9273 6.95163 11.9857 6.95163C13.8523 6.95163 15.4332 8.18246 15.9582 9.87996C15.3048 8.95829 14.2957 8.33413 13.1348 8.17663Z",
                icon_7: "M12.4757 4.84583L11.8457 5.47583L12.779 6.40916C12.9073 6.55499 12.9715 6.72416 12.9715 6.91666C12.9715 7.10916 12.9073 7.28999 12.779 7.41832L10.7082 9.52416L11.2915 10.1542L13.409 8.04833C13.7182 7.70416 13.8698 7.32499 13.8698 6.91666C13.8698 6.50833 13.7182 6.12333 13.409 5.77916L12.4757 4.84583ZM10.154 6.02416L9.524 6.65416L9.87984 6.98083C10.0082 7.10916 10.0723 7.28416 10.0723 7.49999C10.0723 7.71583 10.0082 7.89082 9.87984 8.01916L9.524 8.34583L10.154 8.97582L10.4807 8.61999C10.7898 8.27583 10.9473 7.90249 10.9473 7.49999C10.9473 7.07999 10.7898 6.70083 10.4807 6.35083L10.154 6.02416ZM16.2498 6.95166C15.8473 6.95166 15.474 7.10916 15.1298 7.41832L11.8457 10.7083L12.4757 11.2917L15.7307 8.04833C15.8765 7.90249 16.0515 7.82666 16.2498 7.82666C16.4482 7.82666 16.6232 7.90249 16.769 8.04833L17.1248 8.40416L17.7257 7.77416L17.399 7.41832C17.0548 7.10916 16.6698 6.95166 16.2498 6.95166ZM8.08317 8.66666L5.1665 16.8333L13.3332 13.9167L8.08317 8.66666ZM15.0832 10.4517C14.6748 10.4517 14.3015 10.6092 13.9515 10.9183L13.024 11.8458L13.654 12.4758L14.5815 11.5483C14.7273 11.4025 14.8907 11.3267 15.0832 11.3267C15.2757 11.3267 15.4507 11.4025 15.5965 11.5483L16.5415 12.4758L17.154 11.875L16.2207 10.9183C15.8765 10.6092 15.4915 10.4517 15.0832 10.4517Z",
                icon_8: "M16.8335 12.1666H16.2502C16.2502 9.90913 14.4243 8.08329 12.1668 8.08329H11.5835V7.34246C11.9335 7.14413 12.1668 6.76496 12.1668 6.33329C12.1668 5.69163 11.6477 5.16663 11.0002 5.16663C10.3527 5.16663 9.8335 5.69163 9.8335 6.33329C9.8335 6.76496 10.0668 7.14413 10.4168 7.34246V8.08329H9.8335C7.576 8.08329 5.75016 9.90913 5.75016 12.1666H5.16683C4.846 12.1666 4.5835 12.4291 4.5835 12.75V14.5C4.5835 14.8208 4.846 15.0833 5.16683 15.0833H5.75016V15.6666C5.75016 16.3141 6.27516 16.8333 6.91683 16.8333H15.0835C15.731 16.8333 16.2502 16.3141 16.2502 15.6666V15.0833H16.8335C17.1543 15.0833 17.4168 14.8208 17.4168 14.5V12.75C17.4168 12.4291 17.1543 12.1666 16.8335 12.1666ZM9.711 13.625C9.4835 13.1116 8.976 12.75 8.37516 12.75C7.77433 12.75 7.26683 13.1116 7.03933 13.625C6.9635 13.4441 6.91683 13.2516 6.91683 13.0416C6.91683 12.2366 7.57016 11.5833 8.37516 11.5833C9.18016 11.5833 9.8335 12.2366 9.8335 13.0416C9.8335 13.2516 9.78683 13.4441 9.711 13.625ZM14.961 13.625C14.7335 13.1116 14.2085 12.75 13.6252 12.75C13.0418 12.75 12.5168 13.1116 12.2893 13.625C12.2135 13.4441 12.1668 13.2516 12.1668 13.0416C12.1668 12.2366 12.8202 11.5833 13.6252 11.5833C14.4302 11.5833 15.0835 12.2366 15.0835 13.0416C15.0835 13.2516 15.0368 13.4441 14.961 13.625Z"
            },

            agentData: {
                sold: {},
                available: {},
                selectedHouse: null,
            },

            agentDashboard: {
                myProvision: 0,
                myDealCount: 0,
                activeRentals: 0,
                overdueRentals: 0,
                cycleIncome: 0,
                recentDeals: [],
            },

            viewingMinutes: 5,
            viewingJoin: false,
            extendDays: 30,

            rentalData: {
                id: null,
                type: null,
                house: null,
            },

            currentContract: {
                contractType: null,
                buyer: null,
                seller: null,
                houseid: null,
                kaution: null,
                rentprice: null,
                duration: null,
                looking: false,
            },
        };
    },

    computed: {
        // The first storage always exists, the second only after buying it.
        WarehouseBought() {
            return this.warehouse.overview.index === 1 || this.warehouse.overview.second === true;
        },

        WarehousePlaced() {
            return this.warehouse.overview.placed[this.warehouse.overview.index - 1] === true;
        },

        SearchMember() {
            if (!this.members || !this.members.length) return [];
            const search = this.memberSearch.toLowerCase().trim();
            if (!search) return this.members;

            return this.members.filter(m => m.name?.toLowerCase().includes(search));
        },

        SortedSold() {
            return this.FilterAgentList(this.agentData.sold, this.rentedSearch);
        },

        SortedContracts() {
            return this.FilterAgentList(this.agentData.sold, this.vertragSearch)
                .filter(c => c.type === "rented");
        },

        SortedAvailable() {
            return this.FilterAgentList(this.agentData.available, this.availableSearch);
        },

        // The type of the opened house is known before the contract data is loaded.
        IsBought() {
            return ((this.houseData && this.houseData.type) || this.contractData.type) === "bought";
        },

        // For a purchase the field kaution holds the price of the house, not a deposit.
        HasDeposit() {
            return !this.IsBought && Number(this.contractData.kaution) > 0;
        },

        HasPurchasePrice() {
            return this.IsBought && Number(this.contractData.kaution) > 0;
        },

        // The stored contract carries no term in days, the list of the agent does.
        ContractDuration() {
            const id = String(this.currentContract.houseid);
            const house = Object.values(this.agentData.sold || {}).find((entry) => entry && String(entry.id) === id);
            if (!house || !house.rentEnd) return this.$t("common.unknown");

            return this.$t("contract.days_until", { days: house.remainingDays, date: this.DayText(house.rentEnd) });
        },

        ConditionTone() {
            if (this.upkeep.condition >= 70) return "";
            if (this.upkeep.condition >= 40) return "is-warn";

            return "is-crit";
        },

        PlantChip() {
            const stage = this.upkeep.plant ? this.upkeep.plant.stage : "fresh";

            const chip = PLANT_CHIPS[stage] || PLANT_CHIPS.fresh;

            return { text: this.$t(chip.text), tone: chip.tone };
        },

        DefectChip() {
            const defects = this.upkeep.defects || { minor: 0, major: 0 };

            if (defects.major > 0) return { text: this.$t("upkeep.defects_urgent"), tone: "te-status--alert" };
            if (defects.minor > 0) return { text: this.$t("upkeep.defects_open"), tone: "te-status--warn" };

            return { text: this.$t("upkeep.defects_fine"), tone: "" };
        },

        DefectText() {
            const defects = this.upkeep.defects || { minor: 0, major: 0 };
            const parts = [];

            if (defects.minor > 0) parts.push(defects.minor === 1 ? this.$t("upkeep.minor_one") : this.$t("upkeep.minor_many", { count: defects.minor }));
            if (defects.major > 0) parts.push(defects.major === 1 ? this.$t("upkeep.major_one") : this.$t("upkeep.major_many", { count: defects.major }));

            if (parts.length === 0) return this.$t("upkeep.all_fine");

            return this.$t("upkeep.defects_text", { list: parts.join(this.$t("upkeep.and")) });
        },

        LogLabels() {
            const labels = {};
            this.logData.kinds.forEach(k => { labels[k.kind] = k.label; });

            return labels;
        },

        FilteredLog() {
            if (!this.logFilter) return this.logData.entries;

            return this.logData.entries.filter(e => e.kind === this.logFilter);
        }
    },
  
    methods: {
        // Reading $language and $theme makes the template redraw when the language or the
        // theme (currency, number format) changes.
        formatMoney(amount) {
            return this.$language.code && this.$theme.revision >= 0 ? formatAmount(amount) : "";
        },
        OpenWebsite,
        GetCurrentDate,

        // A moment (Unix seconds) becomes a day in the time zone of the player; dates stored as text stay as they are.
        DayText(value) {
            if (typeof value !== "number") return value || "";
            return this.$language.code ? formatDay(new Date(value * 1000)) : "";
        },

        HouseImage(house) {
            return house.image && !house.imageFailed ? house.image : HOUSE_IMAGE_FALLBACK;
        },

        // The preview lies under the photo, so it shows whenever the photo is missing or does not load.
        HousePhoto(image) {
            const preview = `url("${HOUSE_IMAGE_FALLBACK}")`;
            return image ? `url(${JSON.stringify(String(image))}), ${preview}` : preview;
        },

        // Name and kind of the interior. An id without a text of its own is shown readable instead of "unknown":
        // operators add interiors, and their ids are the only name there is.
        InteriorLabel(house) {
            const id = String(house.interiorId || "");
            const numbered = id.match(/^(modern|house)_(\d+)$/);
            let name;

            if (house.interiorLabel) name = house.interiorLabel;
            else if (id === "") name = this.$t("common.unknown");
            else if (id === "default") name = this.$t("rental.interior_default");
            else if (numbered && numbered[1] === "modern") name = this.$t("rental.interior_modern", { number: numbered[2] });
            else if (numbered) name = this.$t("rental.interior_house", { number: numbered[2] });
            else name = id.replace(/_/g, " ").replace(/(^|\s)[a-z]/g, (letter) => letter.toUpperCase());

            return `${name} · ${house.isShell ? this.$t("rental.kind_shell") : this.$t("rental.kind_interior")}`;
        },

        FilterAgentList(source, search) {
            const list = Array.isArray(source) ? source : Object.values(source || {});
            const term = (search || "").toString().toLowerCase().trim();

            return list
                .filter(item => item)
                .filter(item => {
                    if (!term) return true;
                    return String(item.id).includes(term) || (item.label || "").toLowerCase().includes(term);
                })
                .sort((a, b) => (parseInt(a.id, 10) || 0) - (parseInt(b.id, 10) || 0));
        },

        SwitchPage(page) {
            if (this.currentPage === page) return;
            
            if (page === "management") {
                this.GetMembersData();
            } else if (page === "warehouse") {
                this.GetWarehouseData();
            } else if (page === "upkeep") {
                this.upkeep = emptyUpkeep();
                this.LoadUpkeep();
            } else if (page === "settings") {
                this.GetSettingsData();

                if (this.houseData.isOwner) {
                    this.GetLogData();
                }
            }

            this.currentPage = page;
        },

        InteractBell(type, data) {
            if (type === "accept") {
                fetchNui("housing/acceptBell", { house_id: data.house_id, playerid: data.playerid }).then((response) => {
                    if (response) {
                        this.ringBellData = this.ringBellData.filter((bell) => bell.playerid !== data.playerid);
                    }
                });
            } else if (type === "decline") {
                fetchNui("housing/declineBell", { house_id: data.house_id, playerid: data.playerid }).then((response) => {
                    if (response) {
                        this.ringBellData = this.ringBellData.filter((bell) => bell.playerid !== data.playerid);
                    }
                });
            }
        },

        GetMembersData() {
            const houseId = this.houseData?.house_id;
            if (!houseId) return;

            fetchNui("housing/getMemberData", { house_id: houseId })
            .then((result) => {
                if (result) {
                    this.members = result || [];
                } else {
                    this.currentPage = "mainmenu";
                }
            });
        },

        GetWarehouseData() {
            const houseId = this.houseData?.house_id;
            if (!houseId) return;

            fetchNui("housing/getWarehouseData", { house_id: houseId, index: this.warehouse.overview.index })
            .then((result) => {
                if (result?.overview) this.warehouse.overview = result.overview;
                this.warehouse.slots = result?.warehouseslots || { min: 0, max: 0 };

                if (result?.weights) {
                    this.warehouse.weights = result.weights;
                } else {
                    this.currentPage = "mainmenu";
                }
            });
        },

        GetSettingsData() {
            const houseId = this.houseData?.house_id;
            if (!houseId) return;

            fetchNui("housing/getSettingsData", { house_id: houseId })
            .then((result) => {
                if (result) {
                    this.bellSign.icon = result?.settings?.icon || this.bellSign.icon;
                    this.bellSign.colour = result?.settings?.colour || this.bellSign.colour;
                    this.alarmData.stage = result?.alarm.stage;
                    this.alarmData.chance = result?.alarm.chance;
                    this.alarmData.maxStage = result?.alarm.maxStage;
                    this.alarmData.stages = result?.alarm.stages || [];

                    this.contractData.type = result?.contract.type;
                    this.contractData.kaution = result?.contract.kaution;
                    this.contractData.duration = result?.contract.duration;
                    this.contractData.ownerName = result?.contract.ownerName;
                    this.contractData.nextDue = result?.contract.nextDue;
                    this.contractData.isOverdue = result?.contract.isOverdue;
                    this.contractData.rentEnd = result?.contract.rentEnd;
                    this.contractData.remainingDays = result?.contract.remainingDays;
                } else {
                    this.currentPage = "mainmenu";
                }
            });
        },

        OpenCameras() {
            const houseId = this.houseData?.house_id;
            if (!houseId) return;

            fetchNui("housing/openCameras", { house_id: houseId });
        },

        UpgradeAlarm(current, max) {
            if (current === null || max === null) return;

            const houseId = this.houseData?.house_id;
            if (!houseId) return;

            fetchNui("housing/upgradeAlarm", { 
                house_id: houseId,
                current_stage: current,
                max_stage: max,
                price: this.alarmData.stages.find((stage) => stage.level === current + 1)?.price
            }).then((response) => {
                if (response) {
                    this.GetSettingsData();
                } else {
                    this.currentPage = "mainmenu";
                }
            });
        },

        SwitchWarehouse(index) {
            this.warehouse.overview.index = index;
            this.GetWarehouseData();
        },

        // Closes the interface: the spot is placed while walking, at its place in the house.
        PlaceSpot(kind) {
            const houseId = this.houseData?.house_id;
            if (!houseId || !this.warehouse.overview.mayPlace) return;

            fetchNui("housing/placeSpot", { house_id: houseId, kind: kind });
        },

        BuySecondWarehouse() {
            const houseId = this.houseData?.house_id;
            if (!houseId) return;

            fetchNui("housing/buySecondWarehouse", { house_id: houseId, price: this.warehouse.overview.secondPrice })
            .then((response) => {
                if (response) this.GetWarehouseData();
            });
        },

        UpgradeWarehouse() {
            const houseId = this.houseData?.house_id;
            if (!houseId) return;

            fetchNui("housing/upgradeWarehouse", { house_id: houseId, index: this.warehouse.overview.index, price: this.warehouse.overview.upgradePrice })
            .then((response) => {
                if (response) {
                    this.GetWarehouseData();
                }
            });
        },

        LoadUpkeep() {
            const houseId = this.houseData?.house_id;
            if (!houseId) return;

            fetchNui("housing/upkeepPage", { house_id: houseId })
            .then((result) => {
                if (!result) {
                    this.currentPage = "mainmenu";
                    return;
                }

                const power = result.power || null;
                // an empty Lua table arrives as {}, not []
                if (power && !Array.isArray(power.packages)) power.packages = [];

                this.upkeep = {
                    loaded: true,
                    busy: false,
                    owner: result.owner === true,
                    condition: Number(result.condition) || 0,
                    plant: result.plant || null,
                    defects: result.defects || null,
                    power: power,
                };
            });
        },

        // Every action waits for the server and reloads afterwards: the page shows what
        // was really booked, not what the click intended.
        UpkeepAct(name, extra) {
            const houseId = this.houseData?.house_id;
            if (!houseId || this.upkeep.busy) return;

            this.upkeep.busy = true;

            fetchNui(name, Object.assign({ house_id: houseId }, extra || {}))
            .then(() => {
                this.LoadUpkeep();
            });
        },

        GetLogData() {
            const houseId = this.houseData?.house_id;
            if (!houseId) return;

            this.logData = { loading: true, entries: [], kinds: [], days: this.logData.days };
            this.logFilter = "";

            fetchNui("housing/getLog", { house_id: houseId })
            .then((result) => {
                if (result?.ok) {
                    this.logData = {
                        loading: false,
                        // an empty Lua table arrives as {}, not []
                        entries: Array.isArray(result.entries) ? result.entries : [],
                        kinds: Array.isArray(result.kinds) ? result.kinds : [],
                        days: result.days || 30,
                    };
                } else {
                    this.logData.loading = false;
                }
            });
        },

        formatWeight(grams) {
            const kg = (Number(grams) || 0) / 1000;
            if (this.$language.code && window.TEUI) return window.TEUI.fmt.number(kg, { decimals: 2 });
            return kg.toFixed(2);
        },

        formatLogTime(time) {
            const date = new Date(time * 1000);
            const pad = (n) => String(n).padStart(2, "0");

            return `${formatDay(date)} ${pad(date.getHours())}:${pad(date.getMinutes())}`;
        },

        GetWarehouseInfo(type) {
            if (!this.warehouse) return null;

            switch (type) {
                case "weightWarehouse":
                    return this.warehouse.weights?.warehouse || { min: 0, max: 0 };
                
                case "slots":
                    return this.warehouse.slots || { min: 0, current: 0, max: 0 };
                
                case "capWarehouse": {
                    const w = this.warehouse.weights?.warehouse;
                    return (w && w.max > 0) ? ((w.min / w.max) * 100).toFixed(0) : "0";
                }

            }
        },

        GetRankLabel(perms) {
            return this.$t(RANK_LABELS[perms] || RANK_LABELS.default);
        },

        // The server reports "Online" or "Offline".
        StatusLabel(status) {
            return status === "Online" ? this.$t("member.online") : this.$t("member.offline");
        },

        // What only the owner grants cannot be changed by a key with the manage right.
        RightLocked(right) {
            return right.ownerOnly === true && !(this.houseData && this.houseData.isOwner);
        },

        RightsSummary(member) {
            if (!member) return "";
            if (member.keyType === "owner") return this.$t("member.all_rights");

            const perms = member.perms || {};
            const given = this.keyRights.filter((right) => perms[right.name] === true);

            if (given.length === 0) return this.$t("member.access_only");
            if (given.length === this.keyRights.length) return this.$t("member.all_rights");
            if (given.length === 1) return given[0].label;
            return this.$t("member.rights_count", { count: given.length });
        },

        ToggleSelectAgent(house, type, isChecked) { 
            if (isChecked) {
                this.$set(house, 'selectedType', type);
            } else {
                this.$set(house, 'selectedType', 'rented'); 
            }
        },

        SelectObject(house, type) {
            if (!house || house === undefined) return;

            if (type === "buy") {
                if (!house.selectedType || typeof house.selectedType === undefined) {
                    return this.Notify("error", this.$t("error.choose_type"));
                }

                this.rentalData.type = type;
                this.rentalData.house = house;
            } else if (type === "manage") {
                this.rentalData.type = type;
                this.rentalData.house = house;
            }

            this.currentPopUp = 'rental';
        },

        ShowObjectOptions(house) {
            if (!house) return;

            this.rentalData.type = 'market';
            this.rentalData.house = house;
            this.viewingJoin = false;
            this.currentPopUp = 'rental';
        },

        ChangeInterior() {
            const house = this.rentalData.house;

            if (!house || !house.id) {
                return this.Notify("error", this.$t("error.invalid_object"));
            }

            fetchNui("housing/changeInterior", { house_id: house.id }).then((response) => {
                if (response) {
                    this.ClosePopUp();
                }
            });
        },

        RemoveObject(house) {
            if (!house || !house.id) {
                return this.Notify("error", this.$t("error.invalid_object"));
            }

            fetchNui("housing/deleteObject", { house_id: house.id }).then((response) => {
                if (response) {
                    this.ClosePopUp();
                }
            });
        },

        ShowContract(houseId) {
            if (!houseId) return;

            this.rentalData.house = {
                id: houseId,
                selectedType: "rented"
            };

            fetchNui("housing/requestContract", { house_id: houseId }).then((data) => {
                if (data) {
                    this.currentContract.contractType = "agent";

                    this.currentContract.buyer = data.buyer;
                    this.currentContract.seller = data.seller;
                    this.currentContract.houseid = data.houseid;
                    this.currentContract.date = data.date;
                    this.currentContract.duration = data.duration;
                    this.currentContract.kaution = data.kaution;
                    this.currentContract.rentprice = data.rentprice;

                    this.currentContract.looking = true;

                    this.screen.contract = true;
                } else {
                    this.Notify("error", this.$t("error.contract_load"));
                }

                this.screen.active = false;
            });
        },

        DeleteRental(data) {
            if (!data || !data.id) {
                return this.Notify("error", this.$t("error.rental_data"));
            }

            fetchNui("housing/deleteRental", { house_id: data.id }).then((response) => {
                if (response) {
                    this.ClosePopUp();
                    this.CloseUI();
                    this.rentalData.id = null;
                    this.rentalData.house = null;
                }
            });
        },

        ExtendRental() {
            if (!this.rentalData || !this.rentalData.house || !this.rentalData.house.id) {
                return this.Notify("error", this.$t("error.invalid_object"));
            }

            if (this.rentalData.house.type !== "rented") {
                return this.Notify("error", this.$t("error.extend_rent_only"));
            }

            let days = parseInt(this.extendDays, 10);
            if (!Number.isFinite(days) || days <= 0) {
                return this.Notify("error", this.$t("error.days"));
            }
            if (days > 365) days = 365;

            fetchNui("housing/extendRental", {
                house_id: this.rentalData.house.id,
                days: days
            }).then((response) => {
                if (response) {
                    this.ClosePopUp();
                }
            });
        },

        StopContract() {
            const houseId = this.houseData?.house_id;
            if (!houseId) return;

            fetchNui("housing/stopContract", { house_id: houseId }).then((response) => {
                if (response) {
                    this.CloseUI();
                }
            });
        },

        CreateRental(data) {
            if (!this.rentalData.id || !this.rentalData.house) {
                return this.Notify("error", this.$t("error.rental_data"));
            }

            const type = this.rentalData.house.selectedType;
            if (type !== "rented" && type !== "bought") {
                return this.Notify("error", this.$t("error.choose_type_first"));
            }

            fetchNui("housing/createRental", {
                target_id: this.rentalData.id,
                house: this.rentalData.house,
                type: type
            }).then((response) => {
                if (response) {
                    this.ClosePopUp();
                }
            });
        },

        StartViewing() {
            if (!this.rentalData || !this.rentalData.house || !this.rentalData.house.id) {
                return this.Notify("error", this.$t("error.invalid_object"));
            }

            const targetId = parseInt(this.rentalData.id, 10);
            if (!Number.isFinite(targetId) || targetId <= 0) {
                return this.Notify("error", this.$t("error.player_id"));
            }

            let minutes = parseInt(this.viewingMinutes, 10);
            if (!Number.isFinite(minutes) || minutes <= 0) minutes = 5;
            if (minutes > 15) minutes = 15;

            fetchNui("housing/startViewing", {
                target_id: targetId,
                house_id: this.rentalData.house.id,
                minutes: minutes,
                join: this.viewingJoin === true
            }).then((response) => {
                if (response) {
                    this.ClosePopUp();
                }
            });
        },

        FinishRental() {
            if (!this.currentContract || !this.currentContract.houseid) {
                return this.Notify("error", this.$t("error.contract_data"));
            }

            const type = this.rentalData?.house?.selectedType;
            const toInt = (v) => {
                const n = parseInt(v, 10);
                return Number.isFinite(n) ? n : 0;
            };

            const kaution = toInt(this.currentContract.kaution);
            if (kaution <= 0 || kaution > 2000000000) {
                return this.Notify("error", this.$t("error.deposit"));
            }
            this.currentContract.kaution = kaution;

            if (type === "rented") {
                const duration = toInt(this.currentContract.duration);
                const rentprice = toInt(this.currentContract.rentprice);
                if (duration <= 0 || duration > 365) {
                    return this.Notify("error", this.$t("error.duration"));
                }
                if (rentprice <= 0 || rentprice > 2000000000) {
                    return this.Notify("error", this.$t("error.rent"));
                }
                this.currentContract.duration = duration;
                this.currentContract.rentprice = rentprice;
            }

            fetchNui("housing/finishRental", {
                contract: this.currentContract
            }).then((response) => {
                if (response) {
                    this.CloseContract();
                }
            });
        },

        AddKeyAccess(playerId) {
            if (!playerId) return this.Notify("error", this.$t("error.no_player_id"));

            const houseId = this.houseData?.house_id;
            if (!houseId) return this.Notify("error", this.$t("error.no_house"));

            fetchNui("housing/addKeyAccess", { 
                house_id: houseId,
                playerid: playerId,
                rights: this.memberInvite.rights
            }).then((success) => {
                if (success) {
                    this.GetMembersData();
                    this.ClosePopUp();
                    this.memberInvite.id = null;
                }
            });
        },

        UpdateMemberKey(memberData) {  
            const houseId = this.houseData?.house_id;
            if (!houseId || !memberData) return;

            fetchNui("housing/updateKeyAccess", { 
                house_id: houseId,
                identifier: memberData.identifier,
                rights: this.selectedRights
            }).then((success) => {
                if (success) {
                    this.GetMembersData();
                    this.ClosePopUp();
                }
            });
        },

        RemoveMember(memberData) {
            const houseId = this.houseData?.house_id;
            if (!houseId || !memberData) return;

            fetchNui("housing/removeKeyAccess", { 
                house_id: houseId,
                identifier: memberData.identifier
            }).then((success) => {
                if (success) {
                    this.GetMembersData();
                    this.ClosePopUp();
                }
            });
        },

        OpenPopUp(type, data = null) {
            this.selectedMember = data;
            // On a copy: only "Save" applies the ticks.
            this.selectedRights = Object.assign({}, (data && data.perms) || {});
            if (type === 'memberInvite') {
                const rights = {};
                this.keyRights.forEach((right) => { if (right.default === true) rights[right.name] = true; });
                this.memberInvite.rights = rights;
            }
            this.currentPopUp = type;
        },

        ClosePopUp() {
            this.currentPopUp = "";
            this.selectedMember = null;
        },

        DeletePost(postId) {
            fetchNui("housing/deletePost", {
                house_id: this.houseData.house_id,
                postId: postId 
            }).then((response) => {
                if (response) {
                    this.postsData = this.postsData.filter((post) => post.id !== postId);
                }
            });
        },

        Notify(type, message) {
            if (!type) {
                type = "error";
            }

            if (!message) {
                message = this.$t("error.no_message");
            }

            fetchNui("housing/notify", { type: type, message: message });
        },

        SetBellSign(icon, colour) {
            if (!icon || !colour) return;

            const houseId = this.houseData?.house_id;
            if (!houseId) return;

            fetchNui("housing/setBellSign", { 
                house_id: houseId,
                icon: icon,
                colour: colour
            }).then((response) => {
                if (response) {
                    this.GetSettingsData();
                }
            });
        },

        CloseUI() {
            this.ClosePopUp();
            fetchNui("housing/closeUI", {});
        },

        CloseContract() {
            this.currentContract = {
                contractType: null,
                buyer: null,
                seller: null,
                houseid: null,
                kaution: null,
                rentprice: null,
                duration: null,
                looking: false,
            };
            this.rentalData = {
                id: null,
                type: null,
                house: null,
            };
            fetchNui("housing/closeContract", {});
        },

        MountMesh() {
            if (window.TEMesh) window.TEMesh.mount(this.$el);
        },

        handleMessage(event) {
            const self = this;
            const { action, data } = event.data;

            if (action === "ToggleUI") {
                if (data) {
                    self.screen.active = true;
                    self.screen.housing = true;
                } else {
                    self.screen.active = false;
                    self.screen.housing = false;
                }

                self.currentPage = "mainmenu";
            } else if (action === "SetHouseData") {
                self.houseData = data.info;
                self.keyRights = Array.isArray(data.keyRights) ? data.keyRights : [];
                self.streetData = data.street;
                self.postsData = data.posts;
                self.paymentData = data.account;
                self.iconColors = data.configSettings.bellsign.colours;
                self.houseData.image = data.image
                self.alarmData.stage = data.info?.alarm ?? 0;

            } else if (action === "SetRingBellData") {
                self.ringBellData.push(data);
                if (self.ringBellData.length > 20) self.ringBellData.shift();
            } else if (action === "SetAgentMenu") {
                if (data) {
                    self.screen.active = true;
                } else {
                    self.screen.active = false;
                }

                self.currentPage = "agentmenu";
            } else if (action === "SetAgentData") {
                self.agentData.sold = data.soldList;
                self.agentData.available = data.availableList;
            } else if (action === "SetAgentDashboard") {
                self.agentDashboard = {
                    myProvision: data.myProvision || 0,
                    myDealCount: data.myDealCount || 0,
                    activeRentals: data.activeRentals || 0,
                    overdueRentals: data.overdueRentals || 0,
                    cycleIncome: data.cycleIncome || 0,
                    recentDeals: data.recentDeals || [],
                };
            } else if (action === "ShowContract") {
                if (data) {
                    self.currentContract.contractType = data.contractType;
                    self.currentContract.buyer = data.buyer;
                    self.currentContract.seller = data.seller;
                    self.currentContract.houseid = data.houseId;
                    self.currentContract.date = data.date;
                    self.screen.contract = true;
                } else {
                    self.screen.contract = false;
                }

                self.screen.active = false;
            } else if (action === "LastPayment") {
                self.lastPaymentData.unshift(data);

                if (self.lastPaymentData.length > 10) {
                    self.lastPaymentData.pop();
                }
            }
        }
    },

    mounted() {
        this.MountMesh();
        window.addEventListener("message", this.handleMessage);
        document.addEventListener("keydown", (event) => {
            if (event.key === "Escape") {
                if (this.screen.active) {
                    this.CloseUI();
                } else if (this.screen.contract) {
                    this.CloseContract();
                }
            }
        });
    },

    // Pages and popups hang on v-if and v-show: after every redraw register the
    // newly added mesh surfaces. TEMesh skips the ones already registered.
    updated() {
        this.MountMesh();
    },

    beforeDestroy() {
        if (window.TEMesh) window.TEMesh.unmount(this.$el);
        window.removeEventListener("message", this.handleMessage);
    }
};
</script>

<style>
/* ============================================================================
   te_housing, interface following TE UI 5

   Tokens and .te components come globally from te-tokens.css and
   te-ui.css. This stylesheet only holds what the resource itself
   needs: the dimensions of the views (section LAYOUT) and the places where
   a system component is fitted into the existing markup
   (section COMPONENTS at the end).

   Sizes are in rem. 1rem is 16px at 1080p, the former unit 1vh
   equals 0.675rem. The interface thus scales with the system's root
   size, see style/main.css for low screens.

   Deliberately not scoped: otherwise Vue appends attribute selectors whose
   specificity clashes with the .te classes (chapter 09).
   ============================================================================ */

/* ============================================================================
   LAYOUT OF THE CONTAINERS
   Flex direction and alignment of the containers. Every selector weighs one
   class (the context sits in :where), so the rules further down still
   override these as they need to.
   ============================================================================ */
.form,
._message-delete,
._accept,
._cancel,
._name-filter,
._rank-filter,
._beitritt-filter,
._rechte-filter,
._status-filter,
._item-status,
._entry-button,
.te-btn:where(.hs-storebar__move > *),
._open-btn,
._upgrade-btn:where(._header-btns > *),
._left-icon:where(._color-left > *),
._color-1,
._color-2,
._color-3,
._color-4,
._color-5,
._color-6,
._color-7,
._color-8,
._save-btn:where(._bellschild-ctn > *),
._k-e-text,
._one-right,
._right-date:where(._item-right > *),
._rent-btn,
._popup-manage,
._header-right:where(._manage-header > *),
._beigetreten-text:where(._inner-right > *),
._status-text:where(._inner-right > *),
._popup-rental,
._header-right:where(._rental-header > *),
._uhrzeit-text:where(._inner-right > *),
._risiko-text:where(._inner-right > *),
._popup-access,
._header-right:where(._access-header > *),
._agent-stroke {
    align-items: center;
    display: flex;
    justify-content: center;
}
._ctn,
._left-mainpage,
._payment-list,
._payment-left,
._payment-right,
._right-mainpage,
._mailbox,
._mail-list,
._mail-item,
._item-message,
._bell,
._bell-list,
._bell-item,
._manage-ctn,
._manage-search,
._member-list,
._warehouse-inv,
._capacity-weight,
._upkeep-ctn,
._settings-ctn,
._bellschild-ctn,
._bells-settings,
._contractinfo-ctn,
._list-left,
._list-right,
._alarmanlage-ctn,
._log-ctn,
._log-list,
._agent-ctn,
._dash-card,
._left-boxes,
._rented-ctn,
._rented-list,
._vertrag-ctn,
._vertrag-list,
._readyobj-list,
._readyobj-item,
._manage-inner,
._inner-left,
._inner-right,
._rental-inner,
._access-inner,
._contract-ctn,
._contract-agent:where(._contract-ctn > *),
._agent-header:where(._contract-agent > *),
._sign-buyer,
._sign-markler {
    align-items: flex-start;
    display: flex;
    flex-direction: column;
    justify-content: flex-start;
}
.hs-masthead,
._housing-owner,
._item-header,
._searchbar,
._filter,
.hs-storebar,
._settings-info,
._bells-header,
._bs-header,
._icon-choice,
._color-choice,
._contractinfo-header,
._alarmanlage-header,
._stage-1,
._log-header,
._agentmain,
._rented-header,
._vertrag-header,
._readyobj-header,
._item-info,
._manage-header:where(._manage-inner > *),
._rental-header,
._access-header,
._access-playername,
._header-main,
._header-numberdate,
._agent-signing {
    align-items: center;
    display: flex;
    justify-content: space-between;
    width: 100%;
}
._left-header,
._info-title,
._info-sub,
._category,
._category-list,
._mainmenu,
._mainmenu-stroke,
._management,
._management-stroke,
._warehouse,
._warehouse-stroke,
._upkeep,
._upkeep-stroke,
._settings,
._settings-stroke:where(._settings > *),
._mainpage-ctn,
._header:where(._left-mainpage > *),
._housing-address,
._object-status,
._owner-left,
._left-stroke,
._owner-right,
._p-header,
._payment-stroke,
._mieter,
._zahlart,
._zahlung,
._datum,
._absender,
._status,
._mieter-text:where(._payment-right > *),
._zahlart-text:where(._payment-right > *),
._zahlung-text:where(._payment-right > *),
._datum-text:where(._payment-right > *),
._absender-text:where(._payment-right > *),
._status-text:where(._payment-right > *),
._mail-header,
._left-content,
._content-stroke,
._message-files,
._file-item,
._bell-header,
._left-search,
._search-stroke,
._search-input:where(._left-search > *),
._item-name,
._name-stroke,
._item-rank,
._item-beitritt,
._item-rechte,
._warehouse-ctn,
._capacity-left,
._upkeep-header,
._settings-header,
._info-left,
._bell-info,
._header-left,
._choice-left,
._color-left,
._contract-inner,
._inner-stroke,
._inner-list,
._contract,
._kaution:where(._list-left > *),
._einbehalten,
._mietdauer:where(._list-left > *),
._contract-right,
._kaution-right,
._einbehalten-right,
._mietdauer-right,
._mieter-right,
._alarm-boxes,
._anlage-info,
._one-left,
._log-empty,
._item-left,
._agent-header:where(._agent-ctn > *),
._rental-box,
._sell-box,
._manage-text,
._manage-list,
._list-stroke,
._list-inner,
._rang,
._beigetreten,
._rechte,
._rang-text:where(._inner-right > *),
._rechte-text:where(._inner-right > *),
.hs-right,
._rental-text:where(._rental-inner > *),
._rental-list,
._person,
._standort,
._uhrzeit,
._objekt,
._risiko,
._person-text:where(._inner-right > *),
._input-text,
._standort-text:where(._inner-right > *),
._objekt-text:where(._inner-right > *),
._access-text,
._playername-left,
._main-left,
._number,
._agent-info,
._agent-nummer-mietdauer,
._agent-finanziell-info,
._agent-kaution-mietpreis,
._agent-mieter-name,
._agent-mietname,
._sign-left {
    align-items: center;
    display: flex;
    justify-content: flex-start;
}
._scriptinfo,
._left-text:where(._owner-left > *) {
    align-items: flex-start;
    display: flex;
    flex-direction: column;
    justify-content: center;
}
._right-header,
._right-content,
._info-right,
._payment-date,
._payment-option,
._header-right:where(._bells-header > *),
._choice-right,
._color-right,
._header-right:where(._contractinfo-header > *),
._header-right:where(._log-header > *),
._item-right,
._header-right:where(._rented-header > *),
._header-right:where(._vertrag-header > *),
._header-right:where(._readyobj-header > *),
._date {
    align-items: center;
    display: flex;
    justify-content: flex-end;
}
._housing-image {
    align-items: flex-end;
    display: flex;
    justify-content: space-between;
}
._last-payment,
._wareinv-header,
._alarm-stages,
._stages-list,
._access-list {
    align-items: flex-start;
    display: flex;
    flex-direction: column;
    justify-content: flex-start;
    width: 100%;
}
._payment,
._capacity-slots {
    align-items: flex-start;
    display: flex;
    justify-content: flex-start;
}
._item-content,
._item-buttons,
._rented-item,
._vertrag-item {
    align-items: center;
    display: flex;
    justify-content: space-between;
}
._mail-empty,
._empty-text,
._bell-empty,
._no-entry,
._entry-header,
._agent-footer {
    align-items: center;
    display: flex;
    flex-direction: column;
    justify-content: center;
}
._manage-header:where(._manage-ctn > *),
._right-lower,
._agent-dashboard,
._info-checkboxes,
._viewing-row {
    align-items: center;
    display: flex;
    justify-content: flex-start;
    width: 100%;
}
._member-item,
._header-btns {
    align-items: center;
    display: flex;
    width: 100%;
}
.hs-storebar__move {
    align-items: center;
    display: flex;
}
._header-infos {
    display: flex;
    width: 100%;
}
._capacity-right,
._sign-right {
    align-items: flex-end;
    display: flex;
    flex-direction: column;
    justify-content: center;
}
._contract-btn,
._upgrade-btn:where(._alarm-stages > *),
._save-btn:where(._popup-btns > *),
._remove-member,
._access-btn,
._agent-btn {
    align-items: center;
    display: flex;
    justify-content: center;
    width: 100%;
}
._log-item {
    display: flex;
    justify-content: space-between;
}
._right-boxes {
    align-items: center;
    display: flex;
    flex-direction: column;
    justify-content: flex-start;
}
.hs-rights {
    display: flex;
    flex-direction: column;
    width: 100%;
}
.hs-right__text {
    display: flex;
    flex-direction: column;
}
._popup-btns {
    align-items: center;
    display: flex;
    flex-direction: column;
    justify-content: center;
    width: 100%;
}
._header-stroke:where(._agent-header > *) {
    width: 100%;
}

.hs-panel {
    /* Surface of a row inside a block. The same value the system uses for
       hovering a list row: light enough to lift the row off the block
       without opening a third card level. */
    --hs-row: rgba(255, 255, 255, .03);
}

/* ============================================================================
   LAYOUT
   Dimensions, spacing and arrangement of the views. Color, type and radii
   appear in it only as tokens.
   ============================================================================ */

.form {
    position: relative;
    display: flex;
    align-items: center;
    justify-content: center;
    width: 100vw;
    height: 100vh;
}

._ctn {
    --hs-grow: 4.2rem;
    width: calc(59.6257rem + var(--hs-grow) * 2);
    height: 53.1252rem;
    gap: 1.5624rem;
    padding: 1.8756rem;
}

._ctn ._header {
    height: 3.9372rem;
}

._ctn ._header ._left-header {
    width: auto;
    gap: 1.8756rem;
}

._ctn ._header ._left-header ._scriptinfo {
    height: 100%;
    width: auto;
    gap: 0.6252rem;
}

._ctn ._header ._left-header ._scriptinfo ._info-title {
    width: auto;
    height: 1.8756rem;
    gap: 0.312rem;
}

._ctn ._header ._left-header ._scriptinfo ._info-title ._title-icon {
    width: 1.1256rem;
    height: 1.1256rem;
}

._ctn ._header ._left-header ._scriptinfo ._info-title ._title-icon svg {
    width: 100%;
    height: 100%;
}

._ctn ._header ._left-header ._scriptinfo ._info-title ._title-text {
    height: 100%;
}

._ctn ._header ._left-header ._scriptinfo ._info-title ._title-text span {
    color: var(--te-fg);
    font-family: var(--te-font-display);
    font-size: var(--te-t-h3);
    font-weight: 500;
    line-height: var(--te-lh-h3);
    letter-spacing: var(--te-ls-h3);
    white-space: nowrap;
}

._ctn ._header ._left-header ._scriptinfo ._info-sub {
    width: 14.562rem;
    height: auto;
    gap: 0.312rem;
}

._ctn ._header ._left-header ._scriptinfo ._info-sub span {
    color: var(--te-fg-3);
    font-size: var(--te-t-meta);
    font-weight: 400;
    line-height: 1.35;
}

._ctn ._header ._left-header ._category {
    width: auto;
    height: 100%;
    gap: 0.6252rem;
}

._ctn ._header ._left-header ._category ._categorydot {
    width: 0.8124rem;
    height: 0.8124rem;
}

._ctn ._header ._left-header ._category ._categorydot svg {
    width: 100%;
    height: 100%;
}

._ctn ._header ._left-header ._category ._category-list {
    width: auto;
}

._ctn ._header ._left-header ._category ._category-list ._mainmenu {
    width: auto;
    gap: 0.312rem;
}

._ctn ._header ._left-header ._category ._category-list ._mainmenu ._arrow,
._ctn ._header ._left-header ._category ._category-list ._management ._arrow,
._ctn ._header ._left-header ._category ._category-list ._warehouse ._arrow,
._ctn ._header ._left-header ._category ._category-list ._upkeep ._arrow,
._ctn ._header ._left-header ._category ._category-list ._settings ._arrow {
    display: none;
}

._ctn ._header ._left-header ._category ._category-list ._mainmenu.is-active ._arrow,
._ctn ._header ._left-header ._category ._category-list ._management.is-active ._arrow,
._ctn ._header ._left-header ._category ._category-list ._warehouse.is-active ._arrow,
._ctn ._header ._left-header ._category ._category-list ._upkeep.is-active ._arrow,
._ctn ._header ._left-header ._category ._category-list ._settings.is-active ._arrow {
    width: 0.75rem;
    height: 0.75rem;
    display: flex;
    margin-left: 0.312rem;
}

._ctn ._header ._left-header ._category ._category-list ._mainmenu.is-active ._arrow svg,
._ctn ._header ._left-header ._category ._category-list ._management.is-active ._arrow svg,
._ctn ._header ._left-header ._category ._category-list ._warehouse.is-active ._arrow svg,
._ctn ._header ._left-header ._category ._category-list ._upkeep.is-active ._arrow svg,
._ctn ._header ._left-header ._category ._category-list ._settings.is-active ._arrow svg {
    width: 100%;
    height: 100%;
}

._ctn ._header ._left-header ._category ._category-list ._management,
._ctn ._header ._left-header ._category ._category-list ._warehouse,
._ctn ._header ._left-header ._category ._category-list ._upkeep,
._ctn ._header ._left-header ._category ._category-list ._settings {
    width: auto;
    gap: 0.312rem;
}

._ctn ._header ._left-header ._category ._category-list ._mainmenu ._mainmenu-icon,
._ctn ._header ._left-header ._category ._category-list ._management ._management-icon,
._ctn ._header ._left-header ._category ._category-list ._warehouse ._warehouse-icon,
._ctn ._header ._left-header ._category ._category-list ._upkeep ._upkeep-icon,
._ctn ._header ._left-header ._category ._category-list ._settings ._settings-icon {
    width: 1.3752rem;
    height: 1.3752rem;
}

._ctn ._header ._left-header ._category ._category-list ._mainmenu ._mainmenu-icon svg,
._ctn ._header ._left-header ._category ._category-list ._management ._management-icon svg,
._ctn ._header ._left-header ._category ._category-list ._warehouse ._warehouse-icon svg,
._ctn ._header ._left-header ._category ._category-list ._upkeep ._upkeep-icon svg,
._ctn ._header ._left-header ._category ._category-list ._settings ._settings-icon svg {
    width: 100%;
    height: 100%;
}

._ctn ._header ._left-header ._category ._category-list ._mainmenu ._mainmenu-text,
._ctn ._header ._left-header ._category ._category-list ._management ._management-text,
._ctn ._header ._left-header ._category ._category-list ._warehouse ._warehouse-text,
._ctn ._header ._left-header ._category ._category-list ._upkeep ._upkeep-text,
._ctn ._header ._left-header ._category ._category-list ._settings ._settings-text {
    height: auto;
    width: auto;
}

._ctn ._header ._right-header {
    width: auto;
    height: 100%;
}

._ctn ._header ._right-header ._close-btn svg {
    width: 100%;
    height: 100%;
}

._ctn ._mainpage-ctn {
    width: 100%;
    height: 44.0628rem;
    gap: 1.2504rem;
}

._ctn ._mainpage-ctn ._left-mainpage {
    width: calc(27.312rem + var(--hs-grow));
    padding: 1.2504rem;
    border-radius: var(--te-r-ctrl);
    gap: 1.2504rem;
    background: var(--te-pop);
    height: 100%;
    box-shadow: inset 0 0 0 1px var(--te-line);
}

._ctn ._mainpage-ctn ._left-mainpage ._header {
    width: 100%;
    height: 1.3752rem;
    gap: 0.312rem;
}

._ctn ._mainpage-ctn ._left-mainpage ._header ._header-icon {
    width: 1.3752rem;
    height: 1.3752rem;
}

._ctn ._mainpage-ctn ._left-mainpage ._header ._header-icon svg {
    width: 100%;
    height: 100%;
}

._ctn ._mainpage-ctn ._left-mainpage ._header ._header-text {
    height: auto;
    width: auto;
}

._ctn ._mainpage-ctn ._left-mainpage ._header ._header-text span {
    color: var(--te-fg);
    font-size: var(--te-t-h3);
    font-weight: 500;
    line-height: normal;
    font-family: var(--te-font-display);
    letter-spacing: var(--te-ls-h3);
}

._ctn ._mainpage-ctn ._left-mainpage ._housing-image {
    width: 100%;
    height: calc(12.5004rem + var(--hs-grow) * 0.504);
    padding: 0.9372rem;
    border-radius: var(--te-r-chip);
    background: no-repeat center center;
    background-size: cover;
}

._ctn ._mainpage-ctn ._left-mainpage ._housing-image ._housing-address {
    width: auto;
    gap: 0.312rem;
}

._ctn ._mainpage-ctn ._left-mainpage ._housing-image ._housing-address ._address-icon {
    width: 0.8748rem;
    height: 0.8748rem;
}

._ctn ._mainpage-ctn ._left-mainpage ._housing-image ._housing-address ._address-icon svg {
    width: 100%;
    height: 100%;
}

._ctn ._mainpage-ctn ._left-mainpage ._housing-image ._housing-address ._address-text {
    height: auto;
    width: auto;
}

._ctn ._mainpage-ctn ._left-mainpage ._housing-image ._object-status {
    width: auto;
    height: 1.8756rem;
    padding-right: 0.6252rem;
    gap: 0.1872rem;
}

._ctn ._mainpage-ctn ._left-mainpage ._housing-image ._object-status ._status-icon {
    width: 0.8748rem;
    height: 0.8748rem;
}

._ctn ._mainpage-ctn ._left-mainpage ._housing-image ._object-status ._status-icon svg {
    width: 100%;
    height: 100%;
}

._ctn ._mainpage-ctn ._left-mainpage ._housing-image ._object-status ._status-text {
    height: auto;
    width: auto;
}

._ctn ._mainpage-ctn ._left-mainpage ._housing-owner {
    height: 1.7496rem;
}

._ctn ._mainpage-ctn ._left-mainpage ._housing-owner ._owner-left {
    width: auto;
    height: 100%;
    gap: 0.312rem;
}

._ctn ._mainpage-ctn ._left-mainpage ._housing-owner ._owner-left ._left-stroke {
    width: auto;
    height: 100%;
    gap: 0.1248rem;
}

._ctn ._mainpage-ctn ._left-mainpage ._housing-owner ._owner-left ._left-stroke ._stroke {
    width: 1px;
    height: 100%;
    background: var(--te-line-hard);
}

._ctn ._mainpage-ctn ._left-mainpage ._housing-owner ._owner-left ._left-stroke ._strokeblur {
    width: 0.5004rem;
    height: 100%;
}

._ctn ._mainpage-ctn ._left-mainpage ._housing-owner ._owner-left ._left-text {
    height: 100%;
    width: auto;
    gap: 0.312rem;
}

._ctn ._mainpage-ctn ._left-mainpage ._housing-owner ._owner-left ._left-text h1 {
    height: 0.5004rem;
    color: var(--te-fg-3);
    font-size: var(--te-t-meta);
    font-weight: 400;
    line-height: normal;
}

._ctn ._mainpage-ctn ._left-mainpage ._housing-owner ._owner-left ._left-text span {
    color: var(--te-fg);
    font-size: var(--te-t-h3);
    font-weight: 400;
    line-height: normal;
}

._ctn ._mainpage-ctn ._left-mainpage ._housing-owner ._owner-right {
    width: auto;
    height: 100%;
    gap: 0.312rem;
}

._ctn ._mainpage-ctn ._left-mainpage ._housing-owner ._owner-right ._alarm-text {
    height: auto;
    width: auto;
}

._ctn ._mainpage-ctn ._left-mainpage ._separator {
    width: 100%;
    height: 1px;
    background: var(--te-line-soft);
}

._ctn ._mainpage-ctn ._left-mainpage ._last-payment {
    height: calc(20.7504rem - var(--hs-grow) * 0.504);
    gap: 1.2504rem;
}

._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._p-header {
    width: auto;
    height: 0.8124rem;
    gap: 0.312rem;
}

._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._p-header ._p-header-dot {
    width: 0.8124rem;
    height: 0.8124rem;
}

._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._p-header ._p-header-dot svg {
    width: 100%;
    height: 100%;
}

._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._p-header ._p-header-text {
    height: auto;
    width: auto;
}

._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._p-header ._p-header-text span {
    color: var(--te-fg);
    font-size: var(--te-t-h3);
    font-weight: 500;
    line-height: normal;
    font-family: var(--te-font-display);
    letter-spacing: var(--te-ls-h3);
}

._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list {
    width: 100%;
    height: calc(18.75rem - var(--hs-grow) * 0.504);
    max-height: calc(18.75rem - var(--hs-grow) * 0.504);
    min-height: 0;
    gap: 0.6252rem;
    overflow-x: hidden;
    overflow-y: auto;
}

._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment {
    width: calc(23.1252rem + var(--hs-grow));
    height: 12.6252rem;
    gap: 0.6252rem;
    padding: 0.6252rem;
    border-radius: var(--te-r-chip);
    background: var(--hs-row);
}

._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-stroke {
    width: auto;
    height: 100%;
    gap: 0.1248rem;
}

._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-stroke ._stroke {
    width: 1px;
    height: 100%;
    background: var(--te-line-hard);
}

._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment.success ._payment-stroke ._stroke {
    background: var(--te-line-hard);
}

._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-stroke ._strokeblur {
    width: 0.5004rem;
    height: 100%;
}

._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-left {
    width: 6.75rem;
    height: 100%;
    gap: 0.6252rem;
}

._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-left ._mieter,
._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-left ._zahlart,
._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-left ._zahlung,
._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-left ._datum,
._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-left ._absender,
._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-left ._status {
    width: 100%;
    height: 1.3752rem;
    gap: 0.312rem;
}

._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-left ._mieter ._mieter-icon,
._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-left ._zahlart ._zahlart-icon,
._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-left ._zahlung ._zahlung-icon,
._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-left ._datum ._datum-icon,
._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-left ._absender ._absender-icon,
._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-left ._status ._status-icon {
    width: 1.3752rem;
    height: 1.3752rem;
}

._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-left ._mieter ._mieter-icon svg,
._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-left ._zahlart ._zahlart-icon svg,
._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-left ._zahlung ._zahlung-icon svg,
._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-left ._datum ._datum-icon svg,
._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-left ._absender ._absender-icon svg,
._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-left ._status ._status-icon svg {
    width: 100%;
    height: 100%;
}

._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-left ._mieter ._mieter-text,
._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-left ._zahlart ._zahlart-text,
._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-left ._zahlung ._zahlung-text,
._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-left ._datum ._datum-text,
._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-left ._absender ._absender-text,
._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-left ._status ._status-text {
    height: auto;
    width: auto;
}

._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-left ._mieter ._mieter-text span,
._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-left ._zahlart ._zahlart-text span,
._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-left ._zahlung ._zahlung-text span,
._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-left ._datum ._datum-text span,
._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-left ._absender ._absender-text span,
._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-left ._status ._status-text span {
    color: var(--te-fg-3);
    font-size: var(--te-t-meta);
    font-weight: 400;
    line-height: normal;
}

._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-right {
    width: auto;
    height: 100%;
    gap: 0.6252rem;
    margin-left: 4.3752rem;
}

._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-right ._mieter-text {
    height: 1.3752rem;
}

._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-right ._mieter-text span {
    color: var(--te-fg);
    font-size: var(--te-t-body);
    font-weight: 400;
    line-height: normal;
}

._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-right ._zahlart-text {
    width: auto;
    height: 1.3752rem;
}

._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-right ._zahlart-text span {
    color: var(--te-fg-2);
    font-size: var(--te-t-meta);
    font-weight: 400;
    line-height: normal;
}

._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-right ._zahlung-text {
    height: 1.3752rem;
    width: auto;
    gap: 0.312rem;
}

._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-right ._zahlung-text ._zahlungtext-icon {
    width: 1.3752rem;
    height: 1.3752rem;
}

._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-right ._zahlung-text ._zahlungtext-icon svg {
    width: 100%;
    height: 100%;
}

._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-right ._zahlung-text ._zahlungtext-text {
    height: auto;
    width: auto;
}

._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-right ._zahlung-text ._zahlungtext-text span {
    color: var(--te-fg);
    font-size: var(--te-t-body);
    font-weight: 400;
    line-height: normal;
}

._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-right ._datum-text {
    height: 1.3752rem;
    width: auto;
}

._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-right ._datum-text span {
    color: var(--te-fg);
    font-size: var(--te-t-body);
    font-weight: 400;
    line-height: normal;
}

._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-right ._absender-text {
    height: 1.3752rem;
    width: auto;
}

._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-right ._absender-text span {
    color: var(--te-fg);
    font-size: var(--te-t-body);
    font-weight: 400;
    line-height: normal;
}

._ctn ._mainpage-ctn ._left-mainpage ._last-payment ._payment-list ._payment ._payment-right ._status-text {
    height: 1.3752rem;
    width: auto;
}

._ctn ._mainpage-ctn ._right-mainpage {
    width: calc(27.312rem + var(--hs-grow));
    height: 100%;
    gap: 1.2504rem;
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox,
._ctn ._mainpage-ctn ._right-mainpage ._bell {
    padding: 1.2504rem;
    width: 100%;
    height: 21.312rem;
    border-radius: var(--te-r-ctrl);
    background: var(--te-pop);
    box-shadow: inset 0 0 0 1px var(--te-line);
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox {
    gap: 1.2504rem;
    position: relative;
    background: var(--te-pop);
    border-radius: var(--te-r-ctrl);
    box-shadow: inset 0 0 0 1px var(--te-line);
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-header {
    width: 100%;
    height: 1.3752rem;
    gap: 0.312rem;
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-header ._header-icon {
    width: 1.3752rem;
    height: 1.3752rem;
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-header ._header-icon svg {
    width: 100%;
    height: 100%;
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-header ._header-text {
    height: auto;
    width: auto;
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-header ._header-text span {
    color: var(--te-fg);
    font-size: var(--te-t-h3);
    font-weight: 500;
    line-height: normal;
    font-family: var(--te-font-display);
    letter-spacing: var(--te-ls-h3);
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-list {
    width: 100%;
    height: 16.2504rem;
    max-height: 16.2504rem;
    min-height: 0;
    gap: 0.6252rem;
    overflow-x: hidden;
    overflow-y: auto;
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-list ._mail-item {
    width: calc(23.1252rem + var(--hs-grow));
    min-height: 3.2497rem;
    height: auto;
    padding: 0.6252rem 0.6564rem 0.6252rem 0.6252rem;
    gap: 0.9372rem;
    border-radius: var(--te-r-chip);
    background: var(--hs-row);
    flex-shrink: 0;
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-list ._mail-item ._item-content {
    width: 100%;
    height: 2.0004rem;
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-list ._mail-item ._item-content ._left-content {
    width: auto;
    height: 100%;
    gap: 0.6252rem;
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-list ._mail-item ._item-content ._left-content ._content-stroke {
    width: auto;
    height: 100%;
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-list ._mail-item ._item-content ._left-content ._content-stroke ._stroke {
    width: 1px;
    height: 100%;
    background: var(--te-line-hard);
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-list ._mail-item ._item-content ._left-content ._content-stroke ._strokeblur {
    width: 0.5004rem;
    height: 100%;
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-list ._mail-item.anonym ._item-content ._left-content ._content-stroke ._stroke {
    background: var(--te-line-hard);
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-list ._mail-item ._item-content ._left-content ._content-icon {
    width: 2.0004rem;
    height: 2.0004rem;
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-list ._mail-item ._item-content ._left-content ._content-icon svg {
    width: 100%;
    height: 100%;
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-list ._mail-item ._item-content ._left-content ._content-text {
    height: auto;
    width: auto;
    gap: 0.312rem;
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-list ._mail-item ._item-content ._left-content ._content-text h1 {
    color: var(--te-fg-3);
    font-size: var(--te-t-caps);
    font-weight: 400;
    line-height: normal;
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-list ._mail-item ._item-content ._left-content ._content-text span {
    color: var(--te-fg);
    font-size: var(--te-t-ui);
    font-weight: 500;
    line-height: normal;
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-list ._mail-item ._item-content ._right-content {
    width: auto;
    height: 100%;
    gap: 0.9372rem;
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-list ._mail-item ._item-content ._right-content ._right-stroke {
    width: 1px;
    height: 1.1256rem;
    background: var(--te-line-soft);
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-list ._mail-item ._item-content ._right-content ._right-date {
    width: auto;
    height: auto;
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-list ._mail-item ._item-content ._right-content ._right-date span {
    color: var(--te-fg-3);
    font-size: var(--te-t-meta);
    font-weight: 400;
    line-height: normal;
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-list ._mail-item ._item-content ._right-content ._right-btn {
    width: 0.1884rem;
    height: 0.9372rem;
    flex-shrink: 0;
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-list ._mail-item ._item-content ._right-content ._right-btn svg {
    width: 100%;
    height: 100%;
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-list ._mail-item ._item-message {
    width: 100%;
    height: auto;
    gap: 0.9372rem;
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-list ._mail-item ._item-message ._message-stroke {
    width: 100%;
    height: 1px;
    background: var(--te-line-soft);
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-list ._mail-item ._item-message ._message-text {
    height: auto;
    width: auto;
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-list ._mail-item ._item-message ._message-files {
    width: 100%;
    max-width: 100%;
    min-height: 1.375rem;
    height: auto;
    gap: 0.3125rem 0.625rem;
    flex-wrap: wrap;
    align-content: flex-start;
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-list ._mail-item ._item-message ._message-files ._file-item {
    width: auto;
    height: 1.375rem;
    gap: 0.4375rem;
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-list ._mail-item ._item-message ._message-files ._file-item ._item-icon {
    width: 1.375rem;
    height: 1.375rem;
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-list ._mail-item ._item-message ._message-files ._file-item ._item-icon svg {
    width: 100%;
    height: 100%;
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-list ._mail-item ._item-message ._message-files ._file-item ._item-text {
    height: auto;
    width: auto;
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-list ._mail-item ._item-message ._message-files ._file-item ._item-text span {
    color: var(--te-fg);
    font-size: var(--te-t-meta);
    font-weight: 400;
    line-height: normal;
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-list ._mail-item ._item-message ._message-files ._file-sep {
    width: auto;
    height: auto;
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-list ._mail-item ._item-message ._message-files ._file-sep span {
    color: var(--te-fg);
    font-size: var(--te-t-meta);
    font-weight: 400;
    line-height: normal;
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-list ._mail-item ._item-message ._message-text span {
    color: var(--te-fg-3);
    font-size: var(--te-t-body);
    font-weight: 400;
    line-height: normal;
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-list ._mail-item ._item-message ._message-delete {
    width: auto;
}

._ctn ._mainpage-ctn ._right-mainpage ._bell {
    gap: 0.6252rem;
    position: relative;
    background: var(--te-pop);
    border-radius: var(--te-r-ctrl);
    box-shadow: inset 0 0 0 1px var(--te-line);
}

._ctn ._mainpage-ctn ._right-mainpage ._bell ._bell-header {
    width: 100%;
    height: 1.3752rem;
    gap: 0.312rem;
}

._ctn ._mainpage-ctn ._right-mainpage ._bell ._bell-header ._header-icon {
    width: 1.3752rem;
    height: 1.3752rem;
}

._ctn ._mainpage-ctn ._right-mainpage ._bell ._bell-header ._header-icon svg {
    width: 100%;
    height: 100%;
}

._ctn ._mainpage-ctn ._right-mainpage ._bell ._bell-header ._header-text {
    height: auto;
    width: auto;
}

._ctn ._mainpage-ctn ._right-mainpage ._bell ._bell-header ._header-text span {
    color: var(--te-fg);
    font-size: var(--te-t-h3);
    font-weight: 500;
    line-height: normal;
    font-family: var(--te-font-display);
    letter-spacing: var(--te-ls-h3);
}

._ctn ._mainpage-ctn ._right-mainpage ._bell ._bell-list {
    width: 100%;
    height: 16.8125rem;
    gap: 0.625rem;
    overflow-y: auto;
    overflow-x: hidden;
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-empty,
._ctn ._mainpage-ctn ._right-mainpage ._bell ._bell-empty {
    gap: 0.9375rem;
    position: absolute;
    top: 50%;
    left: 50%;
    transform: translate(-50%, -50%);
    width: auto;
    height: auto;
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-empty ._empty-icon,
._ctn ._mainpage-ctn ._right-mainpage ._bell ._bell-empty ._empty-icon {
    width: 1.125rem;
    height: 1.125rem;
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-empty ._empty-icon svg,
._ctn ._mainpage-ctn ._right-mainpage ._bell ._bell-empty ._empty-icon svg {
    width: 100%;
    height: 100%;
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-empty ._empty-text,
._ctn ._mainpage-ctn ._right-mainpage ._bell ._bell-empty ._empty-text {
    height: auto;
    width: auto;
    gap: 0.625rem;
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-empty ._empty-text h1,
._ctn ._mainpage-ctn ._right-mainpage ._bell ._bell-empty ._empty-text h1 {
    color: var(--te-fg);
    text-align: center;
    font-size: var(--te-t-body);
    font-weight: 400;
    line-height: 0.625rem;
}

._ctn ._mainpage-ctn ._right-mainpage ._mailbox ._mail-empty ._empty-text span,
._ctn ._mainpage-ctn ._right-mainpage ._bell ._bell-empty ._empty-text span {
    width: auto;
    color: var(--te-fg-3);
    text-align: center;
    font-size: var(--te-t-meta);
    font-weight: 400;
    line-height: 0.5rem;
    white-space: nowrap;
}

._ctn ._mainpage-ctn ._right-mainpage ._bell ._bell-list::-webkit-scrollbar {
    width: 0;
    height: 0;
}

._ctn ._mainpage-ctn ._right-mainpage ._bell ._bell-item {
    width: 100%;
    height: 6.6876rem;
    flex-shrink: 0;
    padding: 0.6252rem;
    gap: 0.9372rem;
    border-radius: var(--te-r-chip);
    background: var(--hs-row);
}

._ctn ._mainpage-ctn ._right-mainpage ._bell ._bell-item ._item-header {
    width: 100%;
    height: 2.0004rem;
    gap: 0.312rem;
}

._ctn ._mainpage-ctn ._right-mainpage ._bell ._bell-item ._item-header ._left-header {
    width: auto;
    height: 100%;
    gap: 0.6252rem;
}

._ctn ._mainpage-ctn ._right-mainpage ._bell ._bell-item ._item-header ._left-header ._left-stroke {
    width: auto;
    height: 100%;
    gap: 0.1248rem;
}

._ctn ._mainpage-ctn ._right-mainpage ._bell ._bell-item ._item-header ._left-header ._left-stroke ._stroke {
    width: 1px;
    height: 100%;
    background: var(--te-line-hard);
}

._ctn ._mainpage-ctn ._right-mainpage ._bell ._bell-item ._item-header ._left-header ._left-stroke ._strokeblur {
    width: 0.5004rem;
    height: 100%;
}

._ctn ._mainpage-ctn ._right-mainpage ._bell ._bell-item ._item-header ._left-header ._left-icon {
    width: 2.0004rem;
    height: 2.0004rem;
}

._ctn ._mainpage-ctn ._right-mainpage ._bell ._bell-item ._item-header ._left-header ._left-icon svg {
    width: 100%;
    height: 100%;
}

._ctn ._mainpage-ctn ._right-mainpage ._bell ._bell-item ._item-header ._left-header ._left-text {
    height: auto;
    width: auto;
}

._ctn ._mainpage-ctn ._right-mainpage ._bell ._bell-item ._item-header ._left-header ._left-text h1 {
    color: var(--te-fg-3);
    font-size: var(--te-t-caps);
    font-weight: 400;
    line-height: normal;
}

._ctn ._mainpage-ctn ._right-mainpage ._bell ._bell-item ._item-header ._left-header ._left-text span {
    color: var(--te-fg);
    font-size: var(--te-t-ui);
    font-weight: 500;
    line-height: normal;
}

._ctn ._mainpage-ctn ._right-mainpage ._bell ._bell-item ._item-header ._right-header {
    width: auto;
    height: 100%;
    gap: 0.9372rem;
}

._ctn ._mainpage-ctn ._right-mainpage ._bell ._bell-item ._item-header ._right-header ._right-stroke {
    width: 1px;
    height: 1.1256rem;
    background: var(--te-line-soft);
}

._ctn ._mainpage-ctn ._right-mainpage ._bell ._bell-item ._item-header ._right-header ._right-date {
    width: auto;
    height: auto;
}

._ctn ._mainpage-ctn ._right-mainpage ._bell ._bell-item ._item-header ._right-header ._right-date span {
    color: var(--te-fg-3);
    font-size: var(--te-t-meta);
    font-weight: 400;
    line-height: normal;
}

._ctn ._mainpage-ctn ._right-mainpage ._bell ._bell-item ._item-stroke {
    width: 100%;
    height: 1px;
    background: var(--te-line-soft);
    flex-shrink: 0;
}

._ctn ._mainpage-ctn ._right-mainpage ._bell ._bell-item ._item-buttons {
    width: 100%;
    height: 1.5624rem;
}

._ctn ._mainpage-ctn ._right-mainpage ._bell ._bell-item ._item-buttons ._accept,
._ctn ._mainpage-ctn ._right-mainpage ._bell ._bell-item ._item-buttons ._cancel {
    width: calc(11.4372rem + var(--hs-grow) * 0.5);
}

._ctn ._manage-ctn {
    width: 100%;
    height: 43.8756rem;
    gap: 1.2504rem;
    padding: 1.2504rem 0 0 0;
}

._ctn ._manage-ctn ._manage-header {
    padding-left: 1.2504rem;
    height: 1.3752rem;
    gap: 0.312rem;
}

._ctn ._manage-ctn ._manage-header ._header-icon {
    width: 1.3752rem;
    height: 1.3752rem;
}

._ctn ._manage-ctn ._manage-header ._header-icon svg {
    width: 100%;
    height: 100%;
}

._ctn ._manage-ctn ._manage-header ._header-text {
    height: auto;
    width: auto;
}

._ctn ._manage-ctn ._manage-header ._header-text span {
    color: var(--te-fg);
    font-size: var(--te-t-h3);
    font-weight: 500;
    line-height: normal;
    font-family: var(--te-font-display);
    letter-spacing: var(--te-ls-h3);
}

._ctn ._manage-ctn ._manage-search {
    padding: 0 1.2504rem;
    width: 100%;
    height: auto;
    gap: 0.9372rem;
}

._ctn ._manage-ctn ._manage-search ._searchbar {
    width: 100%;
}

._ctn ._manage-ctn ._manage-search ._searchbar ._left-search {
    width: auto;
    height: 100%;
    gap: 0.625rem;
}

._ctn ._manage-ctn ._manage-search ._searchbar ._left-search ._search-stroke {
    width: auto;
    height: 100%;
    gap: 0.1248rem;
}

._ctn ._manage-ctn ._manage-search ._searchbar ._left-search ._search-stroke ._stroke {
    width: 1px;
    height: 100%;
    background: var(--te-line-hard);
}

._ctn ._manage-ctn ._manage-search ._searchbar ._left-search ._search-stroke ._strokeblur {
    width: 0.5004rem;
    height: 100%;
}

._ctn ._manage-ctn ._manage-search ._searchbar ._left-search ._search-icon {
    width: 2rem;
    height: 2rem;
}

._ctn ._manage-ctn ._manage-search ._searchbar ._left-search ._search-icon svg {
    width: 100%;
    height: 100%;
}

._ctn ._manage-ctn ._manage-search ._searchbar ._left-search ._search-input {
    width: 18.4375rem;
    height: 100%;
}

._ctn ._manage-ctn ._manage-search ._searchbar ._right-search {
    width: auto;
    height: 100%;
    gap: 0.3125rem;
}

._ctn ._manage-ctn ._manage-search ._searchbar ._right-search ._right-icon {
    width: 0.875rem;
    height: 0.875rem;
}

._ctn ._manage-ctn ._manage-search ._searchbar ._right-search ._right-icon svg {
    width: 100%;
    height: 100%;
}

._ctn ._manage-ctn ._manage-search ._searchbar ._right-search ._right-text {
    height: auto;
    width: auto;
}

._ctn ._manage-ctn ._manage-search ._searchbar ._right-search ._right-text span {
    color: var(--te-fg-3);
    font-size: var(--te-t-body);
    font-weight: 400;
    line-height: normal;
}

._ctn ._manage-ctn ._manage-search ._filter {
    width: 100%;
    padding: 0 4.6875rem 0 0.6252rem;
    height: 1rem;
}

._ctn ._manage-ctn ._manage-search ._filter ._name-filter,
._ctn ._manage-ctn ._manage-search ._filter ._rank-filter,
._ctn ._manage-ctn ._manage-search ._filter ._beitritt-filter,
._ctn ._manage-ctn ._manage-search ._filter ._rechte-filter,
._ctn ._manage-ctn ._manage-search ._filter ._status-filter {
    width: auto;
    height: 100%;
    gap: 0.312rem;
}

._ctn ._manage-ctn ._manage-search ._filter ._name-filter ._name-icon,
._ctn ._manage-ctn ._manage-search ._filter ._rank-filter ._rank-icon,
._ctn ._manage-ctn ._manage-search ._filter ._beitritt-filter ._beitritt-icon,
._ctn ._manage-ctn ._manage-search ._filter ._rechte-filter ._rechte-icon,
._ctn ._manage-ctn ._manage-search ._filter ._status-filter ._status-icon {
    width: 1rem;
    height: 1rem;
}

._ctn ._manage-ctn ._manage-search ._filter ._name-filter ._name-icon svg,
._ctn ._manage-ctn ._manage-search ._filter ._rank-filter ._rank-icon svg,
._ctn ._manage-ctn ._manage-search ._filter ._beitritt-filter ._beitritt-icon svg,
._ctn ._manage-ctn ._manage-search ._filter ._rechte-filter ._rechte-icon svg,
._ctn ._manage-ctn ._manage-search ._filter ._status-filter ._status-icon svg {
    width: 100%;
    height: 100%;
}

._ctn ._manage-ctn ._manage-search ._filter ._name-filter ._name-text,
._ctn ._manage-ctn ._manage-search ._filter ._rank-filter ._rank-text,
._ctn ._manage-ctn ._manage-search ._filter ._beitritt-filter ._beitritt-text,
._ctn ._manage-ctn ._manage-search ._filter ._rechte-filter ._rechte-text,
._ctn ._manage-ctn ._manage-search ._filter ._status-filter ._status-text {
    height: auto;
    width: auto;
}

._ctn ._manage-ctn ._manage-search ._filter ._name-filter ._name-text span,
._ctn ._manage-ctn ._manage-search ._filter ._rank-filter ._rank-text span,
._ctn ._manage-ctn ._manage-search ._filter ._beitritt-filter ._beitritt-text span,
._ctn ._manage-ctn ._manage-search ._filter ._rechte-filter ._rechte-text span,
._ctn ._manage-ctn ._manage-search ._filter ._status-filter ._status-text span {
    color: var(--te-fg-3);
    font-size: var(--te-t-caps);
    font-weight: 500;
    line-height: normal;
}

._ctn ._manage-ctn ._manage-search ._filter ._name-filter ._name-arrow,
._ctn ._manage-ctn ._manage-search ._filter ._rank-filter ._rank-arrow,
._ctn ._manage-ctn ._manage-search ._filter ._beitritt-filter ._beitritt-arrow,
._ctn ._manage-ctn ._manage-search ._filter ._rechte-filter ._rechte-arrow,
._ctn ._manage-ctn ._manage-search ._filter ._status-filter ._status-arrow {
    width: 0.625rem;
    height: 0.625rem;
}

._ctn ._manage-ctn ._manage-search ._filter ._name-filter ._name-arrow svg,
._ctn ._manage-ctn ._manage-search ._filter ._rank-filter ._rank-arrow svg,
._ctn ._manage-ctn ._manage-search ._filter ._beitritt-filter ._beitritt-arrow svg,
._ctn ._manage-ctn ._manage-search ._filter ._rechte-filter ._rechte-arrow svg,
._ctn ._manage-ctn ._manage-search ._filter ._status-filter ._status-arrow svg {
    width: 100%;
    height: 100%;
}

._ctn ._manage-ctn ._manage-search ._separator {
    width: 100%;
    height: 1px;
    background: var(--te-line-soft);
    flex-shrink: 0;
}

._ctn ._manage-ctn ._member-list {
    width: 100%;
    height: 29.275rem;
    max-height: 29.275rem;
    min-height: 0;
    gap: 0.9375rem;
    overflow-x: hidden;
    overflow-y: auto;
}

._ctn ._manage-ctn ._member-list::-webkit-scrollbar {
    width: 0;
    height: 0;
}

._ctn ._manage-ctn ._member-list ._member-item {
    width: 100%;
    height: 3.25rem;
    padding: 0 0.9375rem 0 1.25rem;
    flex: 0 0 auto;
}

._ctn ._manage-ctn ._member-list ._member-item:hover {
    border-radius: var(--te-r-chip);
    background: var(--hs-row);
}

._ctn ._manage-ctn ._member-list ._member-item:hover ._item-name ._name-text span,
._ctn ._manage-ctn ._member-list ._member-item:hover ._item-rank span,
._ctn ._manage-ctn ._member-list ._member-item:hover ._item-beitritt span,
._ctn ._manage-ctn ._member-list ._member-item:hover ._item-rechte span {
    color: var(--te-fg);
}

._ctn ._manage-ctn ._member-list ._member-item ._item-name {
    width: calc(11.875rem + var(--hs-grow) * 0.5);
    height: 2rem;
    gap: 0.6252rem;
}

._ctn ._manage-ctn ._member-list ._member-item ._item-name ._name-stroke {
    width: auto;
    height: 100%;
    gap: 0.1248rem;
}

._ctn ._manage-ctn ._member-list ._member-item ._item-name ._name-stroke ._stroke {
    width: 1px;
    height: 100%;
    background: var(--te-line-hard);
}

._ctn ._manage-ctn ._member-list ._member-item ._item-name ._name-stroke ._strokeblur {
    width: 0.5004rem;
    height: 100%;
}

._ctn ._manage-ctn ._member-list ._member-item ._item-name ._name-icon {
    width: 2rem;
    height: 2rem;
}

._ctn ._manage-ctn ._member-list ._member-item ._item-name ._name-icon svg {
    width: 100%;
    height: 100%;
}

._ctn ._manage-ctn ._member-list ._member-item ._item-name ._name-text {
    height: auto;
    width: auto;
    flex-wrap: wrap;
}

._ctn ._manage-ctn ._member-list ._member-item ._item-name ._name-text span,
._ctn ._manage-ctn ._member-list ._member-item ._item-rank span,
._ctn ._manage-ctn ._member-list ._member-item ._item-beitritt span,
._ctn ._manage-ctn ._member-list ._member-item ._item-rechte span {
    color: var(--te-fg-3);
    font-size: var(--te-t-body);
    font-weight: 400;
    line-height: normal;
}

._ctn ._manage-ctn ._member-list ._member-item ._item-rank {
    width: calc(10rem + var(--hs-grow) * 0.5);
}

._ctn ._manage-ctn ._member-list ._member-item ._item-beitritt {
    width: calc(13.1875rem + var(--hs-grow) * 0.5);
}

._ctn ._manage-ctn ._member-list ._member-item ._item-rechte {
    width: calc(9.2125rem + var(--hs-grow) * 0.5);
}

._ctn ._manage-ctn ._member-list ._member-item ._item-status {
    width: auto;
    height: 1.375rem;
}

._ctn ._manage-ctn ._member-list ._member-item ._item-edit {
    margin-left: auto;
}

._ctn ._manage-ctn ._member-list ._member-sep {
    width: 100%;
    height: 1px;
    background: var(--te-line-soft);
    flex-shrink: 0;
}

._ctn ._manage-ctn ._no-entry {
    width: 100%;
    height: auto;
    margin-top: 6.25rem;
    margin-bottom: 4.025rem;
    gap: 0.8748rem;
}

._ctn ._manage-ctn ._no-entry ._entry-header {
    gap: 0.75rem;
    height: auto;
    width: auto;
}

._ctn ._manage-ctn ._no-entry ._entry-header ._header-icon {
    width: 1.125rem;
    height: 1.125rem;
}

._ctn ._manage-ctn ._no-entry ._entry-header ._header-icon svg {
    width: 100%;
    height: 100%;
}

._ctn ._manage-ctn ._no-entry ._entry-header ._header-text {
    height: auto;
    width: auto;
}

._ctn ._manage-ctn ._no-entry ._entry-header ._header-text span {
    color: var(--te-fg-3);
    font-size: var(--te-t-meta);
    font-weight: 400;
    line-height: normal;
}

._ctn ._manage-ctn ._no-entry ._entry-button {
    width: 12.5rem;
}

._ctn ._warehouse-ctn {
    width: 100%;
    height: 43.875rem;
    gap: 1.25rem;
}

._ctn ._warehouse-ctn ._warehouse-inv {
    width: calc(27.3125rem + var(--hs-grow));
    height: 100%;
    border-radius: var(--te-r-ctrl);
    background: var(--te-pop);
    padding: 1.25rem;
    gap: 1.25rem;
    box-shadow: inset 0 0 0 1px var(--te-line);
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header {
    height: 7.125rem;
    gap: 1.25rem;
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-title {
    height: 1.375rem;
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-title ._title-left {
    height: 100%;
    gap: 0.3125rem;
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-title ._title-left ._left-icon {
    width: 1.375rem;
    height: 1.375rem;
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-title ._title-left ._left-icon svg {
    width: 100%;
    height: 100%;
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-title ._title-left ._left-text {
    height: auto;
    width: auto;
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-title ._title-left ._left-text span {
    color: var(--te-fg);
    font-size: var(--te-t-h3);
    font-weight: 500;
    line-height: normal;
    font-family: var(--te-font-display);
    letter-spacing: var(--te-ls-h3);
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-title ._title-right {
    height: 100%;
    gap: 0.3125rem;
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-title ._title-right ._right-arrow {
    width: 0.875rem;
    height: 0.875rem;
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-title ._title-right ._right-arrow svg {
    width: 100%;
    height: 100%;
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-title ._title-right ._right-text {
    height: auto;
    width: auto;
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-title ._title-right ._right-text span {
    color: var(--te-fg-3);
    font-size: var(--te-t-body);
    font-weight: 400;
    line-height: normal;
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-stroke {
    width: 100%;
    height: 1px;
    background: var(--te-line-soft);
    flex-shrink: 0;
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-capacity {
    height: 3.25rem;
    padding: 0.625rem;
    border-radius: var(--te-r-chip);
    background: var(--hs-row);
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-capacity ._capacity-left {
    height: 100%;
    gap: 0.625rem;
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-capacity ._capacity-left ._left-stroke {
    width: auto;
    height: 100%;
    gap: 0.125rem;
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-capacity ._capacity-left ._left-stroke ._stroke {
    width: 1px;
    height: 100%;
    background: var(--te-line-hard);
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-capacity ._capacity-left ._left-stroke ._strokeblur {
    width: 0.5rem;
    height: 100%;
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-capacity ._capacity-left ._left-icon {
    width: 2rem;
    height: 2rem;
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-capacity ._capacity-left ._left-icon svg {
    width: 100%;
    height: 100%;
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-capacity ._capacity-left ._left-text {
    height: auto;
    width: auto;
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-capacity ._capacity-left ._left-text span {
    color: var(--te-fg);
    font-size: var(--te-t-body);
    font-weight: 400;
    line-height: normal;
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-capacity ._capacity-stroke {
    width: 1px;
    height: 1.125rem;
    background: var(--te-line-soft);
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-capacity ._capacity-right {
    width: 13.4375rem;
    height: 2rem;
    gap: 0.5rem;
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-capacity ._capacity-right ._right-upper {
    height: 1rem;
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-capacity ._capacity-right ._right-upper ._capacity-amount {
    width: auto;
    height: 100%;
    gap: 0.3125rem;
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-capacity ._capacity-right ._right-upper ._capacity-amount ._amount-icon {
    width: 1rem;
    height: 1rem;
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-capacity ._capacity-right ._right-upper ._capacity-amount ._amount-icon svg {
    width: 100%;
    height: 100%;
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-capacity ._capacity-right ._right-upper ._capacity-amount ._amount-text {
    height: auto;
    width: auto;
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-capacity ._capacity-right ._right-upper ._capacity-amount ._amount-text ._curr-amount {
    color: var(--te-fg-2);
    font-size: var(--te-t-caps);
    font-weight: 500;
    line-height: normal;
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-capacity ._capacity-right ._right-upper ._capacity-amount ._amount-text span {
    color: var(--te-fg-3);
    font-size: var(--te-t-caps);
    font-weight: 400;
    line-height: normal;
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-capacity ._capacity-right ._right-upper ._capacity-number {
    height: 100%;
    width: auto;
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-capacity ._capacity-right ._right-upper ._capacity-number span {
    color: var(--te-fg);
    font-size: var(--te-t-meta);
    font-weight: 500;
    line-height: normal;
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-capacity ._capacity-right ._right-lower {
    width: 100%;
    height: 0.1875rem;
    border-radius: 999px;
    background: var(--te-gauge-track);
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-capacity ._capacity-right ._right-lower ._lower-fill {
    width: 50%;
    height: 100%;
    border-radius: 999px;
    background: var(--te-gauge-ok);
}

._ctn ._warehouse-ctn ._warehouse-inv {
    width: 100%;
    background: var(--te-pop);
    border-radius: var(--te-r-ctrl);
    box-shadow: inset 0 0 0 1px var(--te-line);
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header {
    height: auto;
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-infos {
    gap: 0.625rem;
    align-items: stretch;
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-infos ._header-capacity {
    flex: 1;
    height: auto;
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-infos ._header-capacity:first-child {
    gap: 0.4rem;
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-infos ._header-capacity ._capacity-left,
._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-infos ._header-capacity ._capacity-right {
    width: 100%;
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-btns {
    gap: 0.625rem;
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-btns ._open-btn,
._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-btns ._upgrade-btn {
    flex: 1;
}

._ctn ._warehouse-ctn ._warehouse-inv ._wareinv-header ._header-btns ._upgrade-btn.deactivated {
    opacity: 0.5;
    cursor: not-allowed;
}

._ctn ._settings-ctn,
._ctn ._upkeep-ctn,
._ctn ._agent-ctn {
    width: 100%;
    height: 43.875rem;
    padding: 1.25rem;
    gap: 1.25rem;
}

._ctn ._agent-ctn ._agentmain {
    width: 100%;
    height: 33.4125rem;
}

._ctn ._agent-ctn ._agent-dashboard {
    width: 100%;
    height: 4.05rem;
    gap: 0.5rem;
}

._ctn ._settings-ctn ._settings-header,
._ctn ._upkeep-ctn ._upkeep-header,
._ctn ._agent-ctn ._agent-header {
    width: 100%;
    height: 1.3752rem;
    gap: 0.3125rem;
}

._ctn ._settings-ctn ._settings-header ._header-icon,
._ctn ._upkeep-ctn ._upkeep-header ._header-icon,
._ctn ._agent-ctn ._agent-header ._header-icon {
    width: 1.3752rem;
    height: 1.3752rem;
}

._ctn ._settings-ctn ._settings-header ._header-icon svg,
._ctn ._upkeep-ctn ._upkeep-header ._header-icon svg,
._ctn ._agent-ctn ._agent-header ._header-icon svg {
    width: 100%;
    height: 100%;
}

._ctn ._settings-ctn ._settings-header ._header-text,
._ctn ._upkeep-ctn ._upkeep-header ._header-text,
._ctn ._agent-ctn ._agent-header ._header-text {
    height: auto;
    width: auto;
}

._ctn ._settings-ctn ._settings-header ._header-text span,
._ctn ._upkeep-ctn ._upkeep-header ._header-text span,
._ctn ._agent-ctn ._agent-header ._header-text span {
    color: var(--te-fg);
    font-size: var(--te-t-h3);
    font-weight: 500;
    line-height: normal;
    font-family: var(--te-font-display);
    letter-spacing: var(--te-ls-h3);
}

._ctn ._settings-ctn ._settings-info {
    height: 3.25rem;
    padding: 0.625rem;
    border-radius: var(--te-r-chip);
    background: var(--hs-row);
}

._ctn ._settings-ctn ._settings-info ._info-left {
    width: auto;
    height: 100%;
    gap: 0.625rem;
}

._ctn ._settings-ctn ._settings-info ._info-left ._left-stroke {
    width: auto;
    height: 100%;
}

._ctn ._settings-ctn ._settings-info ._info-left ._left-stroke ._stroke {
    width: 1px;
    height: 100%;
    background: var(--te-line-hard);
}

._ctn ._settings-ctn ._settings-info ._info-left ._left-stroke ._strokeblur {
    width: 0.5rem;
    height: 100%;
}

._ctn ._settings-ctn ._settings-info ._info-left ._left-text {
    height: auto;
    width: auto;
}

._ctn ._settings-ctn ._settings-info ._info-left ._left-text h1 {
    color: var(--te-fg-3);
    font-size: var(--te-t-caps);
    font-weight: 400;
    line-height: normal;
}

._ctn ._settings-ctn ._settings-info ._info-left ._left-text span {
    color: var(--te-fg);
    font-size: var(--te-t-h3);
    font-weight: 500;
    line-height: normal;
}

._ctn ._settings-ctn ._settings-info ._info-right {
    width: auto;
    height: 100%;
    gap: 1.5625rem;
}

._ctn ._settings-ctn ._settings-info ._info-right ._payment-date,
._ctn ._settings-ctn ._settings-info ._info-right ._payment-option {
    width: auto;
    height: 100%;
    gap: 0.9375rem;
}

._ctn ._settings-ctn ._settings-info ._info-right ._payment-date {
    margin-right: 1.5625rem;
}

._ctn ._settings-ctn ._settings-info ._info-right ._payment-date ._date-stroke,
._ctn ._settings-ctn ._settings-info ._info-right ._payment-option ._option-stroke {
    width: 1px;
    height: 1.125rem;
    background: var(--te-line-soft);
}

._ctn ._settings-ctn ._settings-info ._info-right ._payment-date ._date-text,
._ctn ._settings-ctn ._settings-info ._info-right ._payment-option ._option-text {
    height: auto;
    width: auto;
}

._ctn ._settings-ctn ._settings-info ._info-right ._payment-date ._date-text h1,
._ctn ._settings-ctn ._settings-info ._info-right ._payment-option ._option-text h1 {
    color: var(--te-fg-3);
    font-size: var(--te-t-meta);
    font-weight: 400;
    line-height: normal;
}

._ctn ._settings-ctn ._settings-info ._info-right ._payment-date ._date-text span,
._ctn ._settings-ctn ._settings-info ._info-right ._payment-option ._option-text span {
    color: var(--te-fg);
    font-size: var(--te-t-h3);
    font-weight: 400;
    line-height: normal;
}

._ctn ._settings-ctn ._settings-info ._info-right ._payment-date ._date-text span._rent-paid {
    color: var(--te-fg);
}

._ctn ._settings-ctn ._settings-info ._info-right ._payment-date ._date-text span._rent-overdue {
    color: var(--te-bad);
}

._ctn ._settings-ctn ._settings-info ._info-right ._settings-btn {
    width: 1.6875rem;
    height: 1.6875rem;
}

._ctn ._settings-ctn ._settings-info ._info-right ._settings-btn svg {
    width: 100%;
    height: 100%;
}

._ctn ._settings-ctn ._settings-stroke,
._ctn ._settings-ctn ._settings-stroke2 {
    width: 100%;
    height: 1px;
    background: var(--te-line-soft);
    flex-shrink: 0;
}

._ctn ._settings-ctn ._bell-info {
    width: 100%;
    height: 15.4375rem;
    gap: 1.25rem;
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn,
._ctn ._settings-ctn ._contractinfo-ctn {
    width: calc(26.0625rem + var(--hs-grow));
    height: 100%;
    padding: 0.625rem;
    gap: 0.625rem;
    border-radius: var(--te-r-ctrl);
    background: var(--te-pop);
    box-shadow: inset 0 0 0 1px var(--te-line);
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-header,
._ctn ._settings-ctn ._contractinfo-ctn ._contractinfo-header {
    height: 1.375rem;
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-header ._header-left,
._ctn ._settings-ctn ._contractinfo-ctn ._contractinfo-header ._header-left {
    width: auto;
    height: 100%;
    gap: 0.3125rem;
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-header ._header-left ._left-icon,
._ctn ._settings-ctn ._contractinfo-ctn ._contractinfo-header ._header-left ._left-icon {
    width: 1.3752rem;
    height: 1.3752rem;
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-header ._header-left ._left-icon svg,
._ctn ._settings-ctn ._contractinfo-ctn ._contractinfo-header ._header-left ._left-icon svg {
    width: 100%;
    height: 100%;
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-header ._header-left ._left-text,
._ctn ._settings-ctn ._contractinfo-ctn ._contractinfo-header ._header-left ._left-text {
    height: auto;
    width: auto;
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-header ._header-left ._left-text span,
._ctn ._settings-ctn ._contractinfo-ctn ._contractinfo-header ._header-left ._left-text span {
    color: var(--te-fg);
    font-size: var(--te-t-h3);
    font-weight: 500;
    line-height: normal;
    font-family: var(--te-font-display);
    letter-spacing: var(--te-ls-h3);
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-header ._header-right,
._ctn ._settings-ctn ._contractinfo-ctn ._contractinfo-header ._header-right {
    width: auto;
    height: 100%;
    gap: 0.3125rem;
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-header ._header-right ._right-arrow,
._ctn ._settings-ctn ._contractinfo-ctn ._contractinfo-header ._header-right ._right-arrow {
    width: 0.875rem;
    height: 0.875rem;
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-header ._header-right ._right-arrow svg,
._ctn ._settings-ctn ._contractinfo-ctn ._contractinfo-header ._header-right ._right-arrow svg {
    width: 100%;
    height: 100%;
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-header ._header-right ._right-text,
._ctn ._settings-ctn ._contractinfo-ctn ._contractinfo-header ._header-right ._right-text {
    height: auto;
    width: auto;
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-header ._header-right ._right-text span,
._ctn ._settings-ctn ._contractinfo-ctn ._contractinfo-header ._header-right ._right-text span {
    color: var(--te-fg-3);
    font-size: var(--te-t-body);
    font-weight: 400;
    line-height: normal;
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-stroke,
._ctn ._settings-ctn ._contractinfo-ctn ._contractinfo-stroke {
    width: 100%;
    height: 1px;
    background: var(--te-line-soft);
    flex-shrink: 0;
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings {
    width: 100%;
    height: 9.375rem;
    gap: 0.625rem;
    padding: 0.625rem;
    border-radius: var(--te-r-ctrl);
    background: var(--te-sunk);
    box-shadow: var(--te-shadow-sunk);
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._bs-header {
    width: 100%;
    height: 2rem;
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._bs-header ._header-left {
    width: auto;
    height: 100%;
    gap: 0.625rem;
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._bs-header ._header-left ._left-stroke {
    width: auto;
    height: 100%;
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._bs-header ._header-left ._left-stroke ._stroke {
    width: 1px;
    height: 100%;
    background: var(--te-line-hard);
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._bs-header ._header-left ._left-stroke ._strokeblur {
    width: 0.5rem;
    height: 100%;
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._bs-header ._header-left ._left-icon {
    width: 2rem;
    height: 2rem;
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._bs-header ._header-left ._left-icon svg {
    width: 100%;
    height: 100%;
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._bs-header ._header-left ._left-text {
    height: auto;
    width: auto;
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._bs-header ._header-left ._left-text span {
    color: var(--te-fg);
    font-size: var(--te-t-ui);
    font-weight: 500;
    line-height: normal;
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._bs-header ._header-left ._left-text h1 {
    color: var(--te-fg-3);
    font-size: var(--te-t-caps);
    font-weight: 400;
    line-height: normal;
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._bs-header ._header-right {
    width: 0.875rem;
    height: 0.875rem;
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._bs-header ._header-right svg {
    width: 100%;
    height: 100%;
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._stroke-1 {
    width: 100%;
    height: 1px;
    background: var(--te-line-soft);
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._icon-choice {
    height: 1.375rem;
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._icon-choice ._choice-left {
    width: auto;
    height: 100%;
    gap: 0.4375rem;
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._icon-choice ._choice-left ._left-icon {
    width: 1.375rem;
    height: 1.375rem;
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._icon-choice ._choice-left ._left-icon svg {
    width: 100%;
    height: 100%;
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._icon-choice ._choice-left ._left-text {
    height: auto;
    width: auto;
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._icon-choice ._choice-left ._left-text span {
    color: var(--te-fg);
    font-size: var(--te-t-meta);
    font-weight: 400;
    line-height: normal;
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._icon-choice ._choice-right {
    width: auto;
    height: 100%;
    gap: 0.625rem;
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._icon-choice ._choice-right ._icon-1,
._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._icon-choice ._choice-right ._icon-2,
._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._icon-choice ._choice-right ._icon-3,
._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._icon-choice ._choice-right ._icon-4,
._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._icon-choice ._choice-right ._icon-5,
._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._icon-choice ._choice-right ._icon-6,
._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._icon-choice ._choice-right ._icon-7,
._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._icon-choice ._choice-right ._icon-8 {
    width: 1.375rem;
    height: 1.375rem;
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._icon-choice ._choice-right ._icon-1 svg,
._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._icon-choice ._choice-right ._icon-2 svg,
._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._icon-choice ._choice-right ._icon-3 svg,
._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._icon-choice ._choice-right ._icon-4 svg,
._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._icon-choice ._choice-right ._icon-5 svg,
._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._icon-choice ._choice-right ._icon-6 svg,
._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._icon-choice ._choice-right ._icon-7 svg,
._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._icon-choice ._choice-right ._icon-8 svg {
    width: 100%;
    height: 100%;
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._stroke-2 {
    width: 100%;
    height: 1px;
    background: var(--te-line-soft);
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._color-choice {
    width: 100%;
    height: 1.375rem;
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._color-choice ._color-left {
    width: auto;
    height: 100%;
    gap: 0.4375rem;
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._color-choice ._color-left ._left-icon {
    width: 1.375rem;
    height: 1.375rem;
    padding: 0.125rem 0.1875rem;
    border-radius: var(--te-r-chip);
    background: var(--hs-row);
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._color-choice ._color-left ._left-icon ._icon-color {
    width: 0.875rem;
    height: 0.875rem;
    border-radius: var(--te-r-chip);
    background: var(--te-fg-4);
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._color-choice ._color-left ._left-text {
    height: auto;
    width: auto;
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._color-choice ._color-left ._left-text span {
    color: var(--te-fg);
    font-size: var(--te-t-meta);
    font-weight: 400;
    line-height: normal;
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._color-choice ._color-right {
    width: auto;
    height: 100%;
    gap: 0.625rem;
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._color-choice ._color-right ._color-1,
._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._color-choice ._color-right ._color-2,
._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._color-choice ._color-right ._color-3,
._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._color-choice ._color-right ._color-4,
._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._color-choice ._color-right ._color-5,
._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._color-choice ._color-right ._color-6,
._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._color-choice ._color-right ._color-7,
._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._color-choice ._color-right ._color-8 {
    width: 1.375rem;
    height: 1.375rem;
    border-radius: var(--te-r-chip);
    background: var(--hs-row);
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._color-choice ._color-right ._color-1 ._color-1-fill,
._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._color-choice ._color-right ._color-2 ._color-2-fill,
._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._color-choice ._color-right ._color-3 ._color-3-fill,
._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._color-choice ._color-right ._color-4 ._color-4-fill,
._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._color-choice ._color-right ._color-5 ._color-5-fill,
._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._color-choice ._color-right ._color-6 ._color-6-fill,
._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._color-choice ._color-right ._color-7 ._color-7-fill,
._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._color-choice ._color-right ._color-8 ._color-8-fill {
    width: 0.875rem;
    height: 0.875rem;
    border-radius: var(--te-r-chip);
    background: var(--te-fg-4);
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._bells-settings ._stroke-3 {
    width: 100%;
    height: 1px;
    background: var(--te-line-soft);
}

._ctn ._settings-ctn ._bell-info ._bellschild-ctn ._save-btn {
    width: 100%;
}

._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner {
    width: 100%;
    height: 9.375rem;
    gap: 0.625rem;
}

._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-stroke {
    width: auto;
    height: 100%;
    gap: 0.125rem;
}

._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-stroke ._stroke {
    width: 1px;
    height: 100%;
    background: var(--te-line-hard);
}

._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-stroke ._strokeblur {
    width: 0.5rem;
    height: 100%;
}

._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list {
    width: 100%;
    height: 100%;
    gap: 4.375rem;
}

._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list ._list-left {
    width: 6.25rem;
    height: 100%;
    gap: 0.625rem;
}

._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list ._list-left ._contract,
._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list ._list-left ._kaution,
._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list ._list-left ._einbehalten,
._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list ._list-left ._mietdauer,
._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list ._list-left ._mieter {
    width: 100%;
    height: 1.375rem;
    gap: 0.3125rem;
}

._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list ._list-left ._contract-icon,
._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list ._list-left ._kaution-icon,
._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list ._list-left ._einbehalten-icon,
._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list ._list-left ._mietdauer-icon,
._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list ._list-left ._mieter-icon {
    width: 1.375rem;
    height: 1.375rem;
}

._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list ._list-left ._contract-icon svg,
._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list ._list-left ._kaution-icon svg,
._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list ._list-left ._einbehalten-icon svg,
._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list ._list-left ._mietdauer-icon svg,
._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list ._list-left ._mieter-icon svg {
    width: 100%;
    height: 100%;
}

._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list ._list-left ._contract-text,
._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list ._list-left ._kaution-text,
._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list ._list-left ._einbehalten-text,
._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list ._list-left ._mietdauer-text,
._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list ._list-left ._mieter-text {
    height: auto;
    width: auto;
}

._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list ._list-left ._contract-text span,
._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list ._list-left ._kaution-text span,
._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list ._list-left ._einbehalten-text span,
._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list ._list-left ._mietdauer-text span,
._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list ._list-left ._mieter-text span {
    color: var(--te-fg-3);
    font-size: var(--te-t-meta);
    font-weight: 400;
    line-height: normal;
}

._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list ._list-right {
    width: auto;
    height: 100%;
    gap: 0.625rem;
}

._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list ._list-right ._contract-right,
._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list ._list-right ._kaution-right,
._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list ._list-right ._einbehalten-right,
._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list ._list-right ._mietdauer-right,
._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list ._list-right ._mieter-right {
    width: auto;
    height: 1.375rem;
}

._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list ._list-right ._contract-right span,
._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list ._list-right ._mietdauer-right span,
._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list ._list-right ._einbehalten-right span,
._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list ._list-right ._mieter-right span {
    color: var(--te-fg);
    font-size: var(--te-t-body);
    font-weight: 400;
    line-height: normal;
}

._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list ._list-right ._kaution-right {
    width: auto;
    height: 1.375rem;
}

._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list ._list-right ._einbehalten-right {
    gap: 0.3125rem;
}

._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list ._list-right ._einbehalten-right ._e-r-icon {
    width: 1.375rem;
    height: 1.375rem;
}

._ctn ._settings-ctn ._contractinfo-ctn ._contract-inner ._inner-list ._list-right ._einbehalten-right ._e-r-icon svg {
    width: 100%;
    height: 100%;
}

._ctn ._settings-ctn ._alarm-boxes {
    width: 100%;
    height: 15.0625rem;
    gap: 1.2504rem;
}

._ctn ._agent-ctn ._left-boxes {
    width: calc(26.0625rem + var(--hs-grow));
    height: 100%;
    gap: 1.25rem;
}

._ctn ._agent-ctn ._left-boxes ._rented-ctn,
._ctn ._agent-ctn ._left-boxes ._vertrag-ctn {
    width: 100%;
    flex: 1;
    min-height: 0;
    gap: 0.625rem;
    padding: 0.625rem;
    border-radius: var(--te-r-ctrl);
    background: var(--te-pop);
    box-shadow: inset 0 0 0 1px var(--te-line);
}

._ctn ._agent-ctn ._left-boxes ._rented-ctn ._rented-header,
._ctn ._agent-ctn ._right-boxes ._readyobj-header,
._ctn ._agent-ctn ._left-boxes ._vertrag-ctn ._vertrag-header {
    width: 100%;
    height: 1.3752rem;
    gap: 0.312rem;
}

._ctn ._agent-ctn ._left-boxes ._rented-ctn ._rented-header ._header-left,
._ctn ._agent-ctn ._right-boxes ._readyobj-header ._header-left,
._ctn ._agent-ctn ._left-boxes ._vertrag-ctn ._vertrag-header ._header-left {
    width: auto;
    height: 100%;
    gap: 0.312rem;
}

._ctn ._agent-ctn ._left-boxes ._rented-ctn ._rented-header ._header-left ._left-icon,
._ctn ._agent-ctn ._right-boxes ._readyobj-header ._header-left ._left-icon,
._ctn ._agent-ctn ._left-boxes ._vertrag-ctn ._vertrag-header ._header-left ._left-icon {
    width: 1.3752rem;
    height: 1.3752rem;
}

._ctn ._agent-ctn ._left-boxes ._rented-ctn ._rented-header ._header-left ._left-icon svg,
._ctn ._agent-ctn ._right-boxes ._readyobj-header ._header-left ._left-icon svg,
._ctn ._agent-ctn ._left-boxes ._vertrag-ctn ._vertrag-header ._header-left ._left-icon svg {
    width: 100%;
    height: 100%;
}

._ctn ._agent-ctn ._left-boxes ._rented-ctn ._rented-header ._header-left ._left-text,
._ctn ._agent-ctn ._right-boxes ._readyobj-header ._header-left ._left-text,
._ctn ._agent-ctn ._left-boxes ._vertrag-ctn ._vertrag-header ._header-left ._left-text {
    height: auto;
    width: auto;
}

._ctn ._agent-ctn ._left-boxes ._rented-ctn ._rented-header ._header-left ._left-text span,
._ctn ._agent-ctn ._right-boxes ._readyobj-header ._header-left ._left-text span,
._ctn ._agent-ctn ._left-boxes ._vertrag-ctn ._vertrag-header ._header-left ._left-text span {
    color: var(--te-fg);
    font-size: var(--te-t-h3);
    font-weight: 500;
    line-height: normal;
    font-family: var(--te-font-display);
    letter-spacing: var(--te-ls-h3);
}

._ctn ._agent-ctn ._left-boxes ._rented-ctn ._rented-header ._header-right,
._ctn ._agent-ctn ._right-boxes ._readyobj-header ._header-right,
._ctn ._agent-ctn ._left-boxes ._vertrag-ctn ._vertrag-header ._header-right {
    width: auto;
    height: 100%;
    gap: 0.3125rem;
}

._ctn ._agent-ctn ._left-boxes ._rented-ctn ._rented-header ._header-right ._right-icon,
._ctn ._agent-ctn ._right-boxes ._readyobj-header ._header-right ._right-icon,
._ctn ._agent-ctn ._left-boxes ._vertrag-ctn ._vertrag-header ._header-right ._right-icon {
    width: 0.875rem;
    height: 0.875rem;
}

._ctn ._agent-ctn ._left-boxes ._rented-ctn ._rented-header ._header-right ._right-icon svg,
._ctn ._agent-ctn ._right-boxes ._readyobj-header ._header-right ._right-icon svg,
._ctn ._agent-ctn ._left-boxes ._vertrag-ctn ._vertrag-header ._header-right ._right-icon svg {
    width: 100%;
    height: 100%;
}

._ctn ._agent-ctn ._left-boxes ._rented-ctn ._rented-header ._header-right ._right-text,
._ctn ._agent-ctn ._right-boxes ._readyobj-header ._header-right ._right-text,
._ctn ._agent-ctn ._left-boxes ._vertrag-ctn ._vertrag-header ._header-right ._right-text {
    height: auto;
    width: auto;
}

._ctn ._agent-ctn ._left-boxes ._rented-ctn ._rented-header ._header-right ._right-text span,
._ctn ._agent-ctn ._right-boxes ._readyobj-header ._header-right ._right-text span,
._ctn ._agent-ctn ._left-boxes ._vertrag-ctn ._vertrag-header ._header-right ._right-text span {
    color: var(--te-fg-3);
    font-size: var(--te-t-body);
    font-weight: 400;
    line-height: normal;
}

._ctn ._agent-ctn ._left-boxes ._rented-ctn ._rented-stroke,
._ctn ._agent-ctn ._right-boxes ._readyobj-stroke,
._ctn ._agent-ctn ._left-boxes ._vertrag-ctn ._vertrag-stroke {
    width: 100%;
    height: 1px;
    background: var(--te-line-soft);
}

._ctn ._settings-ctn ._alarm-boxes ._alarmanlage-ctn,
._ctn ._settings-ctn ._alarm-boxes ._log-ctn {
    width: calc(26.0625rem + var(--hs-grow));
    height: 100%;
    padding: 0.625rem;
    border-radius: var(--te-r-ctrl);
    background: var(--te-pop);
    box-shadow: inset 0 0 0 1px var(--te-line);
}

._ctn ._settings-ctn ._alarm-boxes ._alarmanlage-ctn {
    gap: 1.0625rem;
    background: var(--te-pop);
    border-radius: var(--te-r-ctrl);
    box-shadow: inset 0 0 0 1px var(--te-line);
}

._ctn ._settings-ctn ._alarm-boxes ._log-ctn {
    gap: 0.625rem;
    background: var(--te-pop);
    border-radius: var(--te-r-ctrl);
    box-shadow: inset 0 0 0 1px var(--te-line);
}

._ctn ._settings-ctn ._alarm-boxes ._alarmanlage-ctn ._alarmanlage-header,
._ctn ._settings-ctn ._alarm-boxes ._log-ctn ._log-header {
    width: 100%;
    height: 1.3752rem;
    gap: 0.312rem;
}

._ctn ._settings-ctn ._alarm-boxes ._alarmanlage-ctn ._alarmanlage-header ._header-left,
._ctn ._settings-ctn ._alarm-boxes ._log-ctn ._log-header ._header-left {
    width: auto;
    height: 100%;
    gap: 0.3125rem;
}

._ctn ._settings-ctn ._alarm-boxes ._alarmanlage-ctn ._alarmanlage-header ._header-left ._left-icon,
._ctn ._settings-ctn ._alarm-boxes ._log-ctn ._log-header ._header-left ._left-icon {
    width: 1.3752rem;
    height: 1.3752rem;
}

._ctn ._settings-ctn ._alarm-boxes ._alarmanlage-ctn ._alarmanlage-header ._header-left ._left-icon svg,
._ctn ._settings-ctn ._alarm-boxes ._log-ctn ._log-header ._header-left ._left-icon svg {
    width: 100%;
    height: 100%;
}

._ctn ._settings-ctn ._alarm-boxes ._alarmanlage-ctn ._alarmanlage-header ._header-left ._left-text,
._ctn ._settings-ctn ._alarm-boxes ._log-ctn ._log-header ._header-left ._left-text {
    height: auto;
    width: auto;
}

._ctn ._settings-ctn ._alarm-boxes ._alarmanlage-ctn ._alarmanlage-header ._header-left ._left-text span,
._ctn ._settings-ctn ._alarm-boxes ._log-ctn ._log-header ._header-left ._left-text span {
    color: var(--te-fg);
    font-size: var(--te-t-h3);
    font-weight: 500;
    line-height: normal;
    font-family: var(--te-font-display);
    letter-spacing: var(--te-ls-h3);
}

._ctn ._settings-ctn ._alarm-boxes ._alarmanlage-ctn ._anlage-info {
    width: 100%;
    margin-left: 0.625rem;
    padding-left: 0.625rem;
    height: 1.6875rem;
    gap: 0.625rem;
    border-left: 1px solid var(--te-line-hard);
}

._ctn ._settings-ctn ._alarm-boxes ._alarmanlage-ctn ._anlage-info ._info-text {
    height: auto;
    width: 14.375rem;
}

._ctn ._settings-ctn ._alarm-boxes ._alarmanlage-ctn ._anlage-info ._info-text span {
    color: var(--te-fg-3);
    font-size: var(--te-t-body);
    font-weight: 400;
    line-height: normal;
}

._ctn ._settings-ctn ._alarm-boxes ._alarmanlage-ctn ._alarm-stages {
    flex: 1;
    min-height: 0;
    gap: 0.625rem;
}

._ctn ._settings-ctn ._alarm-boxes ._alarmanlage-ctn ._alarm-stages ._stages-list {
    flex: 1;
    min-height: 0;
    width: 100%;
    gap: 0.625rem;
    overflow-x: hidden;
    overflow-y: auto;
}

._ctn ._settings-ctn ._alarm-boxes ._alarmanlage-ctn ._alarm-stages ._stage-1,
._ctn ._settings-ctn ._alarm-boxes ._alarmanlage-ctn ._alarm-stages ._stage-2,
._ctn ._settings-ctn ._alarm-boxes ._alarmanlage-ctn ._alarm-stages ._stage-3 {
    height: 1.75rem;
    flex-shrink: 0;
    padding: 0 0.3125rem;
    border-radius: var(--te-r-chip);
    border: 1px solid var(--te-line);
    background: var(--hs-row);
}

._ctn ._settings-ctn ._alarm-boxes ._alarmanlage-ctn ._alarm-stages ._stage-1 ._one-left,
._ctn ._settings-ctn ._alarm-boxes ._alarmanlage-ctn ._alarm-stages ._stage-2 ._two-left,
._ctn ._settings-ctn ._alarm-boxes ._alarmanlage-ctn ._alarm-stages ._stage-3 ._three-left {
    width: auto;
    height: 100%;
    gap: 0.3125rem;
}

._ctn ._settings-ctn ._alarm-boxes ._alarmanlage-ctn ._alarm-stages ._stage-1 ._one-left ._left-circle,
._ctn ._settings-ctn ._alarm-boxes ._alarmanlage-ctn ._alarm-stages ._stage-2 ._two-left ._left-circle,
._ctn ._settings-ctn ._alarm-boxes ._alarmanlage-ctn ._alarm-stages ._stage-3 ._three-left ._left-circle {
    width: 0.25rem;
    height: 0.25rem;
    border-radius: 50%;
    background: var(--te-fg-3);
}

._ctn ._settings-ctn ._alarm-boxes ._alarmanlage-ctn ._alarm-stages ._stage-1 ._one-left ._left-text,
._ctn ._settings-ctn ._alarm-boxes ._alarmanlage-ctn ._alarm-stages ._stage-2 ._two-left ._left-text,
._ctn ._settings-ctn ._alarm-boxes ._alarmanlage-ctn ._alarm-stages ._stage-3 ._three-left ._left-text {
    height: auto;
    width: auto;
}

._ctn ._settings-ctn ._alarm-boxes ._alarmanlage-ctn ._alarm-stages ._stage-1 ._one-left ._left-text span,
._ctn ._settings-ctn ._alarm-boxes ._alarmanlage-ctn ._alarm-stages ._stage-2 ._two-left ._left-text span,
._ctn ._settings-ctn ._alarm-boxes ._alarmanlage-ctn ._alarm-stages ._stage-3 ._three-left ._left-text span {
    color: var(--te-fg);
    font-size: var(--te-t-meta);
    font-weight: 500;
    line-height: normal;
}

._ctn ._settings-ctn ._alarm-boxes ._alarmanlage-ctn ._alarm-stages ._stage-1.deactivated ._one-left ._left-text span,
._ctn ._settings-ctn ._alarm-boxes ._alarmanlage-ctn ._alarm-stages ._stage-2.deactivated ._two-left ._left-text span,
._ctn ._settings-ctn ._alarm-boxes ._alarmanlage-ctn ._alarm-stages ._stage-3.deactivated ._three-left ._left-text span {
    color: var(--te-fg-3);
}

._ctn ._settings-ctn ._alarm-boxes ._alarmanlage-ctn ._alarm-stages ._stage-1 ._one-right,
._ctn ._settings-ctn ._alarm-boxes ._alarmanlage-ctn ._alarm-stages ._stage-2 ._two-right,
._ctn ._settings-ctn ._alarm-boxes ._alarmanlage-ctn ._alarm-stages ._stage-3 ._three-right {
    width: auto;
}

._ctn ._settings-ctn ._alarm-boxes ._alarmanlage-ctn ._upgrade-btn {
    flex-shrink: 0;
}

._ctn ._settings-ctn ._alarm-boxes ._log-ctn ._log-list {
    flex: 1;
    min-height: 0;
    width: 100%;
    gap: 0.625rem;
    overflow-x: hidden;
    overflow-y: auto;
}

._ctn ._agent-ctn ._left-boxes ._rented-ctn ._rented-list,
._ctn ._agent-ctn ._left-boxes ._vertrag-ctn ._vertrag-list {
    flex: 1;
    min-height: 0;
    width: 100%;
    gap: 0.5937rem;
    overflow-x: hidden;
    overflow-y: auto;
}

._ctn ._settings-ctn ._alarm-boxes ._log-ctn ._log-list ._log-item,
._ctn ._agent-ctn ._left-boxes ._rented-ctn ._rented-list ._rented-item,
._ctn ._agent-ctn ._left-boxes ._vertrag-ctn ._vertrag-list ._vertrag-item {
    width: calc(23.125rem + var(--hs-grow));
    height: 3.25rem;
    padding: 0.625rem 0.6562rem 0.625rem 0.625rem;
    border-radius: var(--te-r-chip);
    background: var(--hs-row);
}

._ctn ._agent-ctn ._left-boxes ._rented-ctn ._rented-list ._rented-item,
._ctn ._agent-ctn ._left-boxes ._vertrag-ctn ._vertrag-list ._vertrag-item {
    height: 4.725rem;
}

._ctn ._settings-ctn ._alarm-boxes ._log-ctn ._log-list ._log-item {
    height: auto;
    min-height: 3.25rem;
    flex-shrink: 0;
}

._ctn ._settings-ctn ._alarm-boxes ._log-ctn ._log-list ._log-item ._item-left,
._ctn ._settings-ctn ._alarm-boxes ._log-ctn ._log-list ._log-item ._item-left ._left-stroke,
._ctn ._settings-ctn ._alarm-boxes ._log-ctn ._log-list ._log-item ._item-right {
    height: auto;
}

._ctn ._settings-ctn ._alarm-boxes ._log-ctn ._log-list ._log-item ._item-left ._left-stroke {
    align-self: stretch;
}

._ctn ._settings-ctn ._alarm-boxes ._log-ctn ._log-list ._log-item ._item-right {
    flex-shrink: 0;
}

._ctn ._settings-ctn ._alarm-boxes ._log-ctn ._log-list ._log-item ._item-left,
._ctn ._agent-ctn ._left-boxes ._rented-ctn ._rented-list ._rented-item ._item-left,
._ctn ._agent-ctn ._left-boxes ._vertrag-ctn ._vertrag-list ._vertrag-item ._item-left {
    width: auto;
    height: 100%;
    gap: 0.625rem;
}

._ctn ._settings-ctn ._alarm-boxes ._log-ctn ._log-list ._log-item ._item-left ._left-stroke,
._ctn ._agent-ctn ._left-boxes ._rented-ctn ._rented-list ._rented-item ._item-left ._left-stroke,
._ctn ._agent-ctn ._left-boxes ._vertrag-ctn ._vertrag-list ._vertrag-item ._item-left ._left-stroke {
    width: auto;
    height: 100%;
    gap: 0.125rem;
}

._ctn ._settings-ctn ._alarm-boxes ._log-ctn ._log-list ._log-item ._item-left ._left-stroke ._stroke {
    width: 1px;
    height: 100%;
    background: var(--te-line-soft);
}

._ctn ._settings-ctn ._alarm-boxes ._log-ctn ._log-list ._log-item._log-alert ._item-left ._left-stroke ._stroke {
    background: var(--te-bad);
}

._ctn ._agent-ctn ._left-boxes ._rented-ctn ._rented-list ._rented-item ._item-left ._left-stroke ._stroke,
._ctn ._agent-ctn ._left-boxes ._vertrag-ctn ._vertrag-list ._vertrag-item ._item-left ._left-stroke ._stroke {
    width: 1px;
    height: 100%;
    background: var(--te-line-hard);
}

._ctn ._settings-ctn ._alarm-boxes ._log-ctn ._log-list ._log-item ._item-left ._left-stroke ._strokeblur,
._ctn ._agent-ctn ._left-boxes ._rented-ctn ._rented-list ._rented-item ._item-left ._left-stroke ._strokeblur,
._ctn ._agent-ctn ._left-boxes ._vertrag-ctn ._vertrag-list ._vertrag-item ._item-left ._left-stroke ._strokeblur {
    width: 0.5004rem;
    height: 100%;
}

._ctn ._agent-ctn ._left-boxes ._rented-ctn ._rented-list ._rented-item ._item-left ._left-icon,
._ctn ._agent-ctn ._left-boxes ._vertrag-ctn ._vertrag-list ._vertrag-item ._item-left ._left-icon {
    width: 2rem;
    height: 2rem;
}

._ctn ._agent-ctn ._left-boxes ._rented-ctn ._rented-list ._rented-item ._item-left ._left-icon svg,
._ctn ._agent-ctn ._left-boxes ._vertrag-ctn ._vertrag-list ._vertrag-item ._item-left ._left-icon svg {
    width: 100%;
    height: 100%;
}

._ctn ._settings-ctn ._alarm-boxes ._log-ctn ._log-list ._log-item ._item-left ._left-text,
._ctn ._agent-ctn ._left-boxes ._rented-ctn ._rented-list ._rented-item ._item-left ._left-text,
._ctn ._agent-ctn ._left-boxes ._vertrag-ctn ._vertrag-list ._vertrag-item ._item-left ._left-text {
    height: auto;
    width: auto;
}

._ctn ._settings-ctn ._alarm-boxes ._log-ctn ._log-list ._log-item ._item-left ._left-text h1,
._ctn ._agent-ctn ._left-boxes ._rented-ctn ._rented-list ._rented-item ._item-left ._left-text h1,
._ctn ._agent-ctn ._left-boxes ._vertrag-ctn ._vertrag-list ._vertrag-item ._item-left ._left-text h1 {
    color: var(--te-fg-3);
    font-size: var(--te-t-caps);
    font-weight: 400;
    line-height: normal;
}

._ctn ._settings-ctn ._alarm-boxes ._log-ctn ._log-list ._log-item ._item-left ._left-text span,
._ctn ._agent-ctn ._left-boxes ._rented-ctn ._rented-list ._rented-item ._item-left ._left-text span,
._ctn ._agent-ctn ._left-boxes ._vertrag-ctn ._vertrag-list ._vertrag-item ._item-left ._left-text span {
    color: var(--te-fg);
    font-size: var(--te-t-ui);
    font-weight: 500;
    line-height: normal;
}

._ctn ._agent-ctn ._left-boxes ._rented-ctn ._rented-list ._rented-item ._item-left ._left-text span._rented-status {
    display: block;
    margin-top: 0.135rem;
    font-size: var(--te-t-meta);
    color: var(--te-fg-3);
}

._ctn ._agent-ctn ._left-boxes ._rented-ctn ._rented-list ._rented-item ._item-left ._left-text span._status-paid {
    color: var(--te-fg);
}

._ctn ._agent-ctn ._left-boxes ._rented-ctn ._rented-list ._rented-item ._item-left ._left-text span._status-overdue {
    color: var(--te-bad);
}

._ctn ._agent-ctn ._left-boxes ._rented-ctn ._rented-list ._rented-item ._item-left ._left-text span._contract-agent,
._ctn ._agent-ctn ._left-boxes ._vertrag-ctn ._vertrag-list ._vertrag-item ._item-left ._left-text span._contract-agent {
    display: block;
    margin-top: 0.135rem;
    font-size: var(--te-t-meta);
    color: var(--te-fg-3);
}

._ctn ._settings-ctn ._alarm-boxes ._log-ctn ._log-list ._log-item ._item-right,
._ctn ._agent-ctn ._left-boxes ._rented-ctn ._rented-list ._rented-item ._item-right,
._ctn ._agent-ctn ._left-boxes ._vertrag-ctn ._vertrag-list ._vertrag-item ._item-right {
    width: auto;
    height: 100%;
    gap: 0.9375rem;
}

._ctn ._settings-ctn ._alarm-boxes ._log-ctn ._log-list ._log-item ._item-right ._right-stroke,
._ctn ._agent-ctn ._left-boxes ._rented-ctn ._rented-list ._rented-item ._item-right ._right-stroke,
._ctn ._agent-ctn ._left-boxes ._vertrag-ctn ._vertrag-list ._vertrag-item ._item-right ._right-stroke {
    width: 1px;
    height: 1.125rem;
    background: var(--te-line-soft);
}

._ctn ._settings-ctn ._alarm-boxes ._log-ctn ._log-list ._log-item ._item-right ._right-date,
._ctn ._agent-ctn ._left-boxes ._rented-ctn ._rented-list ._rented-item ._item-right ._right-date,
._ctn ._agent-ctn ._left-boxes ._vertrag-ctn ._vertrag-list ._vertrag-item ._item-right ._right-date {
    height: auto;
    width: auto;
}

._ctn ._settings-ctn ._alarm-boxes ._log-ctn ._log-list ._log-item ._item-right ._right-date span,
._ctn ._agent-ctn ._left-boxes ._rented-ctn ._rented-list ._rented-item ._item-right ._right-date span,
._ctn ._agent-ctn ._left-boxes ._vertrag-ctn ._vertrag-list ._vertrag-item ._item-right ._right-date span {
    color: var(--te-fg-3);
    font-size: var(--te-t-meta);
    font-weight: 400;
    line-height: normal;
}



._ctn ._settings-ctn ._alarm-boxes ._log-ctn ._log-list ._log-empty {
    width: 100%;
    height: 1.6875rem;
    flex-shrink: 0;
    margin-left: 0.625rem;
    padding-left: 0.625rem;
    border-left: 1px solid var(--te-line-hard);
}

._ctn ._settings-ctn ._alarm-boxes ._log-ctn ._log-list ._log-empty ._info-text span {
    color: var(--te-fg-3);
    font-size: var(--te-t-body);
    font-weight: 400;
    line-height: normal;
}



























































._ctn ._agent-ctn ._agentmain ._right-boxes {
    width: calc(26.0625rem + var(--hs-grow));
    padding: 0.625rem;
    height: 100%;
    gap: 0.625rem;
    border-radius: var(--te-r-ctrl);
    background: var(--te-pop);
    box-shadow: inset 0 0 0 1px var(--te-line);
}

._ctn ._agent-ctn ._agentmain ._right-boxes ._readyobj-list {
    width: 100%;
    height: 34.75rem;
    gap: 0.625rem;
    min-height: 0;
    overflow-x: hidden;
    overflow-y: auto;
}

._ctn ._agent-ctn ._agentmain ._right-boxes ._readyobj-list ._readyobj-item {
    width: calc(23.125rem + var(--hs-grow));
    height: calc(16.5rem + var(--hs-grow) * 0.357);
    gap: 0.625rem;
    padding: 0.625rem;
    border-radius: var(--te-r-chip);
    background: var(--hs-row);
}

._ctn ._agent-ctn ._agentmain ._right-boxes ._readyobj-list ._readyobj-item ._item-image {
    width: calc(21.875rem + var(--hs-grow));
    height: calc(7.8125rem + var(--hs-grow) * 0.357);
    border-radius: var(--te-r-chip);
}

._ctn ._agent-ctn ._agentmain ._right-boxes ._readyobj-list ._readyobj-item ._item-image img {
    width: 100%;
    height: 100%;
    object-fit: cover;
    pointer-events: none;
}

._ctn ._agent-ctn ._agentmain ._right-boxes ._readyobj-list ._readyobj-item ._item-info {
    width: 100%;
    height: 2rem;
}

._ctn ._agent-ctn ._agentmain ._right-boxes ._readyobj-list ._readyobj-item ._item-info ._info-left {
    width: auto;
    height: 100%;
    gap: 0.625rem;
}

._ctn ._agent-ctn ._agentmain ._right-boxes ._readyobj-list ._readyobj-item ._item-info ._info-left ._left-stroke {
    width: auto;
    height: 100%;
    gap: 0.125rem;
}

._ctn ._agent-ctn ._agentmain ._right-boxes ._readyobj-list ._readyobj-item ._item-info ._info-left ._left-stroke ._stroke {
    width: 1px;
    height: 100%;
    background: var(--te-line-hard);
}

._ctn ._agent-ctn ._agentmain ._right-boxes ._readyobj-list ._readyobj-item ._item-info ._info-left ._left-stroke ._strokeblur {
    width: 0.5004rem;
    height: 100%;
}

._ctn ._agent-ctn ._agentmain ._right-boxes ._readyobj-list ._readyobj-item ._item-info ._info-left ._left-icon {
    width: 2rem;
    height: 2rem;
}

._ctn ._agent-ctn ._agentmain ._right-boxes ._readyobj-list ._readyobj-item ._item-info ._info-left ._left-icon svg {
    width: 100%;
    height: 100%;
}

._ctn ._agent-ctn ._agentmain ._right-boxes ._readyobj-list ._readyobj-item ._item-info ._info-left ._left-text {
    height: auto;
    width: auto;
}

._ctn ._agent-ctn ._agentmain ._right-boxes ._readyobj-list ._readyobj-item ._item-info ._info-left ._left-text h1 {
    color: var(--te-fg-3);
    font-size: var(--te-t-caps);
    font-weight: 400;
    line-height: normal;
}

._ctn ._agent-ctn ._agentmain ._right-boxes ._readyobj-list ._readyobj-item ._item-info ._info-left ._left-text span {
    color: var(--te-fg);
    font-size: var(--te-t-ui);
    font-weight: 500;
    line-height: normal;
}

._ctn ._agent-ctn ._agentmain ._right-boxes ._readyobj-list ._readyobj-item ._item-info ._info-right {
    width: auto;
    height: 100%;
    gap: 0.625rem;
}

._ctn ._agent-ctn ._agentmain ._right-boxes ._readyobj-list ._readyobj-item ._info-stroke {
    width: 100%;
    height: 1px;
    background: var(--te-line-soft);
}

._ctn ._agent-ctn ._agentmain ._right-boxes ._readyobj-list ._readyobj-item ._info-checkboxes {
    height: 1.375rem;
    gap: 2.5rem;
}

._ctn ._agent-ctn ._agentmain ._right-boxes ._readyobj-list ._readyobj-item ._info-checkboxes ._rental-box,
._ctn ._agent-ctn ._agentmain ._right-boxes ._readyobj-list ._readyobj-item ._info-checkboxes ._sell-box {
    width: auto;
    height: 100%;
    gap: 0.4375rem;
}

._ctn ._agent-ctn ._agentmain ._right-boxes ._readyobj-list ._readyobj-item ._rent-btn {
    width: 100%;
}

._contract-ctn {
    width: 47.5rem;
    height: 56.5rem;
    gap: 1.5624rem;
    padding: 1.8756rem;
}

._contract-ctn ._header {
    height: 3.9372rem;
}

._contract-ctn ._header ._left-header {
    width: auto;
    gap: 1.8756rem;
}

._contract-ctn ._header ._left-header ._scriptinfo {
    height: 100%;
    width: auto;
    gap: 0.6252rem;
}

._contract-ctn ._header ._left-header ._scriptinfo ._info-title {
    width: auto;
    height: 1.8756rem;
    gap: 0.312rem;
}

._contract-ctn ._header ._left-header ._scriptinfo ._info-title ._title-icon {
    width: 1.1256rem;
    height: 1.1256rem;
}

._contract-ctn ._header ._left-header ._scriptinfo ._info-title ._title-icon svg {
    width: 100%;
    height: 100%;
}

._contract-ctn ._header ._left-header ._scriptinfo ._info-title ._title-text {
    height: 100%;
}

._contract-ctn ._header ._left-header ._scriptinfo ._info-title ._title-text span {
    color: var(--te-fg);
    font-family: var(--te-font-display);
    font-size: var(--te-t-h3);
    font-weight: 500;
    line-height: var(--te-lh-h3);
    letter-spacing: var(--te-ls-h3);
    white-space: nowrap;
}

._contract-ctn ._header ._left-header ._scriptinfo ._info-sub {
    width: 14.562rem;
    height: auto;
    gap: 0.312rem;
}

._contract-ctn ._header ._left-header ._scriptinfo ._info-sub span {
    color: var(--te-fg-3);
    font-size: var(--te-t-meta);
    font-weight: 400;
    line-height: 1.35;
}

._contract-ctn ._header ._right-header {
    width: auto;
    height: 100%;
}

._contract-ctn ._header ._right-header ._close-btn svg {
    width: 100%;
    height: 100%;
}

._contract-ctn ._contract-paper,
._contract-ctn ._contract-agent {
    width: 100%;
    height: 44.125rem;
    gap: 0.9375rem;
    padding: 1.25rem 0 0 0;
    border-radius: var(--te-r-ctrl);
    background: var(--te-pop);
    box-shadow: inset 0 0 0 1px var(--te-line);
}

._contract-ctn ._contract-paper ._paper-header,
._contract-ctn ._contract-agent ._agent-header {
    width: 100%;
    height: 6.25rem;
    gap: 1.25rem;
}

._contract-ctn ._contract-paper ._paper-header ._header-main,
._contract-ctn ._contract-agent ._agent-header ._header-main {
    height: 1.8125rem;
    padding: 0 1.25rem;
}

._contract-ctn ._contract-paper ._paper-header ._header-main ._main-left,
._contract-ctn ._contract-agent ._agent-header ._header-main ._main-left {
    width: auto;
    height: 100%;
    gap: 0.625rem;
}

._contract-ctn ._contract-paper ._paper-header ._header-main ._main-left ._left-icon,
._contract-ctn ._contract-agent ._agent-header ._header-main ._main-left ._left-icon {
    width: 1rem;
    height: 1rem;
}

._contract-ctn ._contract-paper ._paper-header ._header-main ._main-left ._left-icon svg,
._contract-ctn ._contract-agent ._agent-header ._header-main ._main-left ._left-icon svg {
    width: 100%;
    height: 100%;
}

._contract-ctn ._contract-paper ._paper-header ._header-main ._main-left ._left-text,
._contract-ctn ._contract-agent ._agent-header ._header-main ._main-left ._left-text {
    height: auto;
    width: auto;
}

._contract-ctn ._contract-paper ._paper-header ._header-main ._main-left ._left-text h1,
._contract-ctn ._contract-agent ._agent-header ._header-main ._main-left ._left-text h1 {
    color: var(--te-fg);
    font-size: var(--te-t-h2);
    font-weight: 500;
    line-height: normal;
    font-family: var(--te-font-display);
    letter-spacing: var(--te-ls-h3);
}

._contract-ctn ._contract-paper ._paper-header ._header-main ._main-left ._left-text span,
._contract-ctn ._contract-agent ._agent-header ._header-main ._main-left ._left-text span {
    color: var(--te-fg-3);
    font-size: var(--te-t-body);
    font-weight: 400;
    line-height: normal;
}

._contract-ctn ._contract-paper ._paper-header ._header-main ._main-right,
._contract-ctn ._contract-agent ._agent-header ._header-main ._main-right {
    width: auto;
}

._contract-ctn ._contract-paper ._paper-header ._header-stroke,
._contract-ctn ._contract-agent ._agent-header ._header-stroke {
    height: 1px;
    background: var(--te-line-hard);
}

._contract-ctn ._contract-paper ._paper-header ._header-numberdate,
._contract-ctn ._contract-agent ._agent-header ._header-numberdate {
    height: 0.625rem;
    padding: 0 1.25rem;
}

._contract-ctn ._contract-paper ._paper-header ._header-numberdate ._number,
._contract-ctn ._contract-agent ._agent-header ._header-numberdate ._number {
    width: auto;
    height: 100%;
}

._contract-ctn ._contract-paper ._paper-header ._header-numberdate ._number span,
._contract-ctn ._contract-agent ._agent-header ._header-numberdate ._number span {
    color: var(--te-fg-3);
    font-size: var(--te-t-body);
    font-weight: 400;
    line-height: normal;
}

._contract-ctn ._contract-paper ._paper-header ._header-numberdate ._number ._doc-number,
._contract-ctn ._contract-agent ._agent-header ._header-numberdate ._number ._doc-number {
    color: var(--te-fg);
    font-size: var(--te-t-ui);
    font-weight: 500;
    line-height: normal;
}

._contract-ctn ._contract-paper ._paper-header ._header-numberdate ._date,
._contract-ctn ._contract-agent ._agent-header ._header-numberdate ._date {
    width: auto;
    height: 100%;
}

._contract-ctn ._contract-paper ._paper-header ._header-numberdate ._date span,
._contract-ctn ._contract-agent ._agent-header ._header-numberdate ._date span {
    color: var(--te-fg-3);
    font-size: var(--te-t-body);
    font-weight: 400;
    line-height: normal;
}

._contract-ctn ._contract-paper ._paper-header ._header-numberdate ._date ._date-number,
._contract-ctn ._contract-agent ._agent-header ._header-numberdate ._date ._date-number {
    color: var(--te-fg);
    font-size: var(--te-t-ui);
    font-weight: 500;
    line-height: normal;
}

._contract-ctn ._contract-paper ._paper-stroke,
._contract-ctn ._contract-agent ._agent-stroke {
    width: 41.25rem;
    height: 1px;
    background: var(--te-line-soft);
}

._contract-ctn ._contract-agent ._agent-stroke {
    align-self: center;
}

._contract-ctn ._contract-paper ._haus-info,
._contract-ctn ._contract-agent ._agent-info {
    width: 100%;
    padding: 0 1.25rem;
    height: 1rem;
    gap: 0.3125rem;
}

._contract-ctn ._contract-paper ._haus-info ._haus-icon,
._contract-ctn ._contract-agent ._agent-info ._agent-icon {
    width: 1rem;
    height: 1rem;
}

._contract-ctn ._contract-paper ._haus-info ._haus-icon svg,
._contract-ctn ._contract-agent ._agent-info ._agent-icon svg {
    width: 100%;
    height: 100%;
}

._contract-ctn ._contract-paper ._haus-info ._haus-text,
._contract-ctn ._contract-agent ._agent-info ._agent-text {
    width: auto;
    height: 100%;
}

._contract-ctn ._contract-paper ._haus-info ._haus-text span,
._contract-ctn ._contract-agent ._agent-info ._agent-text span {
    color: var(--te-fg-3);
    font-size: var(--te-t-ui);
    font-weight: 500;
    line-height: normal;
}

._contract-ctn ._contract-paper ._hausnummer-mietdauer,
._contract-ctn ._contract-paper ._kaution-mietpreis,
._contract-ctn ._contract-agent ._agent-nummer-mietdauer,
._contract-ctn ._contract-agent ._agent-kaution-mietpreis {
    width: 100%;
    height: 4.0625rem;
    padding: 0 1.25rem;
    gap: 6.25rem;
}

._contract-ctn ._contract-paper ._hausnummer-mietdauer ._hausnummer,
._contract-ctn ._contract-paper ._hausnummer-mietdauer ._mietdauer,
._contract-ctn ._contract-paper ._kaution-mietpreis ._kaution,
._contract-ctn ._contract-paper ._kaution-mietpreis ._mietpreis,
._contract-ctn ._contract-agent ._agent-nummer-mietdauer ._nummer,
._contract-ctn ._contract-agent ._agent-nummer-mietdauer ._mietdauer,
._contract-ctn ._contract-agent ._agent-kaution-mietpreis ._kaution,
._contract-ctn ._contract-agent ._agent-kaution-mietpreis ._mietpreis {
    width: auto;
    height: auto;
}

._contract-ctn ._contract-paper ._hausnummer-mietdauer ._hausnummer h1,
._contract-ctn ._contract-paper ._hausnummer-mietdauer ._mietdauer h1,
._contract-ctn ._contract-paper ._kaution-mietpreis ._kaution h1,
._contract-ctn ._contract-paper ._kaution-mietpreis ._mietpreis h1,
._contract-ctn ._contract-agent ._agent-nummer-mietdauer ._nummer h1,
._contract-ctn ._contract-agent ._agent-nummer-mietdauer ._mietdauer h1,
._contract-ctn ._contract-agent ._agent-kaution-mietpreis ._kaution h1,
._contract-ctn ._contract-agent ._agent-kaution-mietpreis ._mietpreis h1 {
    color: var(--te-fg-3);
    font-size: var(--te-t-meta);
    font-weight: 400;
    line-height: normal;
}

._contract-ctn ._contract-paper ._hausnummer-mietdauer ._hausnummer span,
._contract-ctn ._contract-paper ._hausnummer-mietdauer ._mietdauer span,
._contract-ctn ._contract-paper ._kaution-mietpreis ._kaution span,
._contract-ctn ._contract-paper ._kaution-mietpreis ._mietpreis span,
._contract-ctn ._contract-agent ._agent-nummer-mietdauer ._nummer span,
._contract-ctn ._contract-agent ._agent-nummer-mietdauer ._mietdauer span,
._contract-ctn ._contract-agent ._agent-nummer-mietdauer ._mietdauer input,
._contract-ctn ._contract-agent ._agent-kaution-mietpreis ._kaution span,
._contract-ctn ._contract-agent ._agent-kaution-mietpreis ._mietpreis span,
._contract-ctn ._contract-agent ._agent-kaution-mietpreis ._kaution input,
._contract-ctn ._contract-agent ._agent-kaution-mietpreis ._mietpreis input {
    color: var(--te-fg);
    font-size: var(--te-t-ui);
    font-weight: 500;
    line-height: normal;
}

._contract-ctn ._contract-agent ._agent-nummer-mietdauer ._mietdauer input,
._contract-ctn ._contract-agent ._agent-kaution-mietpreis ._kaution input,
._contract-ctn ._contract-agent ._agent-kaution-mietpreis ._mietpreis input {
    background: transparent;
    padding: 0;
    margin: 0;
    width: 100%;
    min-width: 0;
}

._contract-ctn ._contract-agent ._agent-nummer-mietdauer ._mietdauer input::-webkit-outer-spin-button,
._contract-ctn ._contract-agent ._agent-nummer-mietdauer ._mietdauer input::-webkit-inner-spin-button,
._contract-ctn ._contract-agent ._agent-kaution-mietpreis ._kaution input::-webkit-outer-spin-button,
._contract-ctn ._contract-agent ._agent-kaution-mietpreis ._kaution input::-webkit-inner-spin-button,
._contract-ctn ._contract-agent ._agent-kaution-mietpreis ._mietpreis input::-webkit-outer-spin-button,
._contract-ctn ._contract-agent ._agent-kaution-mietpreis ._mietpreis input::-webkit-inner-spin-button {
    -webkit-appearance: none;
    margin: 0;
}

._contract-ctn ._contract-agent ._agent-nummer-mietdauer ._mietdauer input::placeholder,
._contract-ctn ._contract-agent ._agent-kaution-mietpreis ._kaution input::placeholder,
._contract-ctn ._contract-agent ._agent-kaution-mietpreis ._mietpreis input::placeholder {
    color: var(--te-fg-3);
    font-size: var(--te-t-ui);
    font-weight: 500;
    line-height: normal;
}

._contract-ctn ._contract-paper ._finanziell-info,
._contract-ctn ._contract-paper ._mieter-name,
._contract-ctn ._contract-agent ._agent-finanziell-info,
._contract-ctn ._contract-agent ._agent-mieter-name {
    width: 100%;
    height: 1rem;
    padding: 0 1.25rem;
    gap: 0.3125rem;
}

._contract-ctn ._contract-paper ._finanziell-info ._finanz-icon,
._contract-ctn ._contract-paper ._mieter-name ._mieter-icon,
._contract-ctn ._contract-agent ._agent-finanziell-info ._finanz-icon,
._contract-ctn ._contract-agent ._agent-mieter-name ._mieter-icon {
    width: 1rem;
    height: 1rem;
}

._contract-ctn ._contract-paper ._finanziell-info ._finanz-icon svg,
._contract-ctn ._contract-paper ._mieter-name ._mieter-icon svg,
._contract-ctn ._contract-agent ._agent-finanziell-info ._finanz-icon svg,
._contract-ctn ._contract-agent ._agent-mieter-name ._mieter-icon svg {
    width: 100%;
    height: 100%;
}

._contract-ctn ._contract-paper ._finanziell-info ._finanz-text,
._contract-ctn ._contract-paper ._mieter-name ._mieter-text,
._contract-ctn ._contract-agent ._agent-finanziell-info ._finanz-text,
._contract-ctn ._contract-agent ._agent-mieter-name ._mieter-text {
    width: auto;
    height: 100%;
}

._contract-ctn ._contract-paper ._finanziell-info ._finanz-text span,
._contract-ctn ._contract-paper ._mieter-name ._mieter-text span,
._contract-ctn ._contract-agent ._agent-finanziell-info ._finanz-text span,
._contract-ctn ._contract-agent ._agent-mieter-name ._mieter-text span {
    color: var(--te-fg-3);
    font-size: var(--te-t-ui);
    font-weight: 500;
    line-height: normal;
}

._contract-ctn ._contract-paper ._mietname,
._contract-ctn ._contract-agent ._agent-mietname {
    width: 100%;
    height: 0.875rem;
    padding: 0 1.25rem;
}

._contract-ctn ._contract-paper ._mietname span,
._contract-ctn ._contract-agent ._agent-mietname span {
    color: var(--te-fg);
    font-size: var(--te-t-h2);
    font-weight: 500;
    line-height: normal;
}

._contract-ctn ._contract-paper ._signing,
._contract-ctn ._contract-agent ._agent-signing {
    height: 6.25rem;
    padding: 1.25rem;
}

._contract-ctn ._contract-paper ._signing ._sign-left,
._contract-ctn ._contract-agent ._agent-signing ._sign-left {
    width: auto;
    height: 100%;
    gap: 3.125rem;
}

._contract-ctn ._contract-paper ._signing ._sign-left ._sign-buyer,
._contract-ctn ._contract-paper ._signing ._sign-left ._sign-markler,
._contract-ctn ._contract-agent ._agent-signing ._sign-left ._sign-buyer,
._contract-ctn ._contract-agent ._agent-signing ._sign-left ._sign-markler {
    width: auto;
    height: 100%;
    gap: 0.625rem;
}

._contract-ctn ._contract-paper ._signing ._sign-left ._sign-buyer ._buyer-title,
._contract-ctn ._contract-paper ._signing ._sign-left ._sign-markler ._markler-title,
._contract-ctn ._contract-agent ._agent-signing ._sign-left ._sign-buyer ._buyer-title,
._contract-ctn ._contract-agent ._agent-signing ._sign-left ._sign-markler ._markler-title {
    width: auto;
    height: auto;
}

._contract-ctn ._contract-paper ._signing ._sign-left ._sign-buyer ._buyer-title span,
._contract-ctn ._contract-paper ._signing ._sign-left ._sign-markler ._markler-title span,
._contract-ctn ._contract-agent ._agent-signing ._sign-left ._sign-buyer ._buyer-title span,
._contract-ctn ._contract-agent ._agent-signing ._sign-left ._sign-markler ._markler-title span {
    color: var(--te-fg-3);
    font-size: var(--te-t-body);
    font-weight: 400;
    line-height: normal;
}

._contract-ctn ._contract-paper ._signing ._sign-left ._sign-buyer ._buyer-sign,
._contract-ctn ._contract-paper ._signing ._sign-left ._sign-markler ._markler-sign,
._contract-ctn ._contract-agent ._agent-signing ._sign-left ._sign-buyer ._buyer-sign,
._contract-ctn ._contract-agent ._agent-signing ._sign-left ._sign-markler ._markler-sign {
    width: auto;
    height: 1.875rem;
}

._contract-ctn ._contract-paper ._signing ._sign-left ._sign-buyer ._buyer-sign span,
._contract-ctn ._contract-paper ._signing ._sign-left ._sign-markler ._markler-sign span {
    color: var(--te-fg);
    font-family: 'Homemade Apple', cursive;
    font-size: var(--te-t-ui);
    font-weight: 400;
    line-height: normal;
}

._contract-ctn ._contract-agent ._agent-signing ._sign-left ._sign-buyer ._buyer-sign span,
._contract-ctn ._contract-agent ._agent-signing ._sign-left ._sign-markler ._markler-sign span {
    color: var(--te-fg);
    font-family: 'Homemade Apple', cursive;
    font-size: var(--te-t-ui);
    font-weight: 400;
    line-height: normal;
    border: none;
    background: transparent;
    padding: 0;
    margin: 0;
    width: 100%;
    min-width: 0;
}

._contract-ctn ._contract-agent ._agent-signing ._sign-left ._sign-buyer ._buyer-sign input[type="text"]::placeholder,
._contract-ctn ._contract-agent ._agent-signing ._sign-left ._sign-markler ._markler-sign input[type="text"]::placeholder {
    color: var(--te-fg-3);
    font-size: var(--te-t-body);
    font-weight: 400;
    line-height: normal;
}

._contract-ctn ._contract-paper ._signing ._sign-left ._sign-buyer ._buyer-stroke,
._contract-ctn ._contract-paper ._signing ._sign-left ._sign-markler ._markler-stroke,
._contract-ctn ._contract-agent ._agent-signing ._sign-left ._sign-buyer ._buyer-stroke,
._contract-ctn ._contract-agent ._agent-signing ._sign-left ._sign-markler ._markler-stroke {
    width: 7.8125rem;
    height: 1px;
    background: var(--te-line-hard);
    flex-shrink: 0;
}

._contract-ctn ._contract-paper ._signing ._sign-right,
._contract-ctn ._contract-agent ._agent-signing ._sign-right {
    width: auto;
    height: 100%;
}

._contract-ctn ._contract-paper ._signing ._sign-right h1,
._contract-ctn ._contract-agent ._agent-signing ._sign-right h1 {
    color: var(--te-fg-3);
    font-size: var(--te-t-meta);
    font-weight: 400;
    line-height: normal;
}

._contract-ctn ._contract-paper ._signing ._sign-right span,
._contract-ctn ._contract-agent ._agent-signing ._sign-right span {
    color: var(--te-fg);
    font-size: var(--te-t-h3);
    font-weight: 500;
    line-height: normal;
}

._contract-ctn ._contract-paper ._footer,
._contract-ctn ._contract-agent ._agent-footer {
    width: 100%;
    height: 4.375rem;
    padding: 1.25rem 0;
    gap: 1.25rem;
}

._contract-ctn ._contract-paper ._footer ._footer-stroke,
._contract-ctn ._contract-agent ._agent-footer ._footer-stroke {
    width: 100%;
    height: 1px;
    background: var(--te-line-soft);
    flex-shrink: 0;
}

._contract-ctn ._contract-paper ._footer ._footer-text,
._contract-ctn ._contract-agent ._agent-footer ._footer-text {
    width: auto;
    height: auto;
}

._contract-ctn ._contract-paper ._footer ._footer-text span,
._contract-ctn ._contract-agent ._agent-footer ._footer-text span {
    color: var(--te-fg-3);
    font-size: var(--te-t-body);
    font-weight: 400;
    line-height: normal;
}

._contract-ctn ._agent-btn {
    width: 100%;
}

._ctn ._popup-manage ._manage-inner,
._ctn ._popup-rental ._rental-inner,
._ctn ._popup-alarm ._alarm-inner {
    width: 100%;
    gap: 1.1875rem;
}

._ctn ._popup-manage ._manage-inner ._manage-header,
._ctn ._popup-rental ._rental-inner ._rental-header,
._ctn ._popup-alarm ._alarm-inner ._alarm-header {
    height: 2rem;
}

._ctn ._popup-manage ._manage-inner ._manage-header ._header-left,
._ctn ._popup-rental ._rental-inner ._rental-header ._header-left,
._ctn ._popup-alarm ._alarm-inner ._alarm-header ._header-left {
    width: auto;
    height: 100%;
    gap: 0.625rem;
}

._ctn ._popup-manage ._manage-inner ._manage-header ._header-left ._left-icon,
._ctn ._popup-rental ._rental-inner ._rental-header ._header-left ._left-icon,
._ctn ._popup-alarm ._alarm-inner ._alarm-header ._header-left ._left-icon {
    width: 2rem;
    height: 2rem;
}

._ctn ._popup-manage ._manage-inner ._manage-header ._header-left ._left-icon svg,
._ctn ._popup-rental ._rental-inner ._rental-header ._header-left ._left-icon svg,
._ctn ._popup-alarm ._alarm-inner ._alarm-header ._header-left ._left-icon svg {
    width: 100%;
    height: 100%;
}

._ctn ._popup-manage ._manage-inner ._manage-header ._header-left ._left-text,
._ctn ._popup-rental ._rental-inner ._rental-header ._header-left ._left-text,
._ctn ._popup-alarm ._alarm-inner ._alarm-header ._header-left ._left-text {
    height: auto;
    width: auto;
}

._ctn ._popup-manage ._manage-inner ._manage-header ._header-left ._left-text span,
._ctn ._popup-rental ._rental-inner ._rental-header ._header-left ._left-text span,
._ctn ._popup-alarm ._alarm-inner ._alarm-header ._header-left ._left-text span {
    color: var(--te-fg);
    font-size: var(--te-t-h3);
    font-weight: 500;
    line-height: normal;
    font-family: var(--te-font-display);
    letter-spacing: var(--te-ls-h3);
}

._ctn ._popup-manage ._manage-inner ._manage-header ._header-right,
._ctn ._popup-rental ._rental-inner ._rental-header ._header-right,
._ctn ._popup-alarm ._alarm-inner ._alarm-header ._header-right {
    width: auto;
}

._ctn ._popup-manage ._manage-inner ._manage-text,
._ctn ._popup-rental ._rental-inner ._rental-text,
._ctn ._popup-alarm ._alarm-inner ._alarm-text {
    width: 100%;
    height: 0.8125rem;
    gap: 0.625rem;
}

._ctn ._popup-manage ._manage-inner ._manage-text ._text-circle,
._ctn ._popup-rental ._rental-inner ._rental-text ._text-circle,
._ctn ._popup-alarm ._alarm-inner ._alarm-text ._text-circle {
    width: 0.8125rem;
    height: 0.8125rem;
}

._ctn ._popup-manage ._manage-inner ._manage-text ._text-circle svg,
._ctn ._popup-rental ._rental-inner ._rental-text ._text-circle svg,
._ctn ._popup-alarm ._alarm-inner ._alarm-text ._text-circle svg {
    width: 100%;
    height: 100%;
}

._ctn ._popup-manage ._manage-inner ._manage-text ._text-span,
._ctn ._popup-rental ._rental-inner ._rental-text ._text-span,
._ctn ._popup-alarm ._alarm-inner ._alarm-text ._text-span {
    height: auto;
    width: auto;
}

._ctn ._popup-manage ._manage-inner ._manage-text ._text-span span,
._ctn ._popup-rental ._rental-inner ._rental-text ._text-span span,
._ctn ._popup-alarm ._alarm-inner ._alarm-text ._text-span span {
    color: var(--te-fg-3);
    font-size: var(--te-t-meta);
    font-weight: 400;
    line-height: 1.35;
}

._ctn ._popup-manage ._manage-inner ._manage-stroke,
._ctn ._popup-rental ._rental-inner ._rental-stroke,
._ctn ._popup-alarm ._alarm-inner ._alarm-stroke {
    width: 100%;
    height: 1px;
    background: var(--te-line-soft);
    flex-shrink: 0;
}

._ctn ._popup-manage ._manage-inner ._manage-list {
    height: 7.375rem;
    width: 100%;
    gap: 0.625rem;
}

._ctn ._popup-rental ._rental-inner ._rental-list,
._ctn ._popup-alarm ._alarm-inner ._alarm-list {
    height: 9.375rem;
    width: 100%;
    gap: 0.625rem;
}

._ctn ._popup-manage ._manage-inner ._manage-list ._list-stroke,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-stroke,
._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-stroke {
    width: auto;
    height: 100%;
    gap: 0.1248rem;
    flex-shrink: 0;
    isolation: isolate;
}

._ctn ._popup-manage ._manage-inner ._manage-list ._list-stroke ._stroke,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-stroke ._stroke,
._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-stroke ._stroke {
    width: 1px;
    height: 100%;
    flex-shrink: 0;
    background: var(--te-line-hard);
}

._ctn ._popup-manage ._manage-inner ._manage-list ._list-stroke ._strokeblur,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-stroke ._strokeblur,
._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-stroke ._strokeblur {
    width: 0.5004rem;
    height: 100%;
    flex-shrink: 0;
}

._ctn ._popup-manage ._manage-inner ._manage-list ._list-inner,
._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-inner {
    width: 19.1875rem;
    height: 100%;
    gap: 3.8125rem;
}

._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner {
    width: 19.1875rem;
    height: 100%;
    gap: 2.8rem;
}

._ctn ._popup-manage ._manage-inner ._manage-list ._list-inner ._inner-left,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-left {
    width: 8.0725rem;
    height: 100%;
    gap: 0.625rem;
}

._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-inner ._inner-left {
    width: 5.625rem;
    height: 100%;
    gap: 0.625rem;
}

._ctn ._popup-manage ._manage-inner ._manage-list ._list-inner ._inner-left ._rang,
._ctn ._popup-manage ._manage-inner ._manage-list ._list-inner ._inner-left ._beigetreten,
._ctn ._popup-manage ._manage-inner ._manage-list ._list-inner ._inner-left ._rechte,
._ctn ._popup-manage ._manage-inner ._manage-list ._list-inner ._inner-left ._status,
._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-inner ._inner-left ._person,
._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-inner ._inner-left ._standort,
._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-inner ._inner-left ._uhrzeit,
._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-inner ._inner-left ._typ,
._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-inner ._inner-left ._status,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-left ._person,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-left ._standort,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-left ._uhrzeit,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-left ._objekt,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-left ._risiko {
    width: auto;
    height: 1.375rem;
    gap: 0.3125rem;
}

._ctn ._popup-manage ._manage-inner ._manage-list ._list-inner ._inner-left ._rang ._rang-icon,
._ctn ._popup-manage ._manage-inner ._manage-list ._list-inner ._inner-left ._beigetreten ._beigetreten-icon,
._ctn ._popup-manage ._manage-inner ._manage-list ._list-inner ._inner-left ._rechte ._rechte-icon,
._ctn ._popup-manage ._manage-inner ._manage-list ._list-inner ._inner-left ._status ._status-icon,
._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-inner ._inner-left ._person ._person-icon,
._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-inner ._inner-left ._standort ._standort-icon,
._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-inner ._inner-left ._uhrzeit ._uhrzeit-icon,
._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-inner ._inner-left ._typ ._typ-icon,
._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-inner ._inner-left ._status ._status-icon,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-left ._person ._person-icon,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-left ._standort ._standort-icon,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-left ._uhrzeit ._uhrzeit-icon,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-left ._objekt ._objekt-icon,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-left ._risiko ._risiko-icon {
    width: 1.375rem;
    height: 1.375rem;
}

._ctn ._popup-manage ._manage-inner ._manage-list ._list-inner ._inner-left ._rang ._rang-icon svg,
._ctn ._popup-manage ._manage-inner ._manage-list ._list-inner ._inner-left ._beigetreten ._beigetreten-icon svg,
._ctn ._popup-manage ._manage-inner ._manage-list ._list-inner ._inner-left ._rechte ._rechte-icon svg,
._ctn ._popup-manage ._manage-inner ._manage-list ._list-inner ._inner-left ._status ._status-icon svg,
._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-inner ._inner-left ._person ._person-icon svg,
._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-inner ._inner-left ._standort ._standort-icon svg,
._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-inner ._inner-left ._uhrzeit ._uhrzeit-icon svg,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-left ._objekt ._objekt-icon svg,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-left ._risiko ._risiko-icon svg,
._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-inner ._inner-left ._typ ._typ-icon svg,
._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-inner ._inner-left ._status ._status-icon svg,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-left ._person ._person-icon svg,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-left ._standort ._standort-icon svg,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-left ._uhrzeit ._uhrzeit-icon svg,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-left ._objekt ._objekt-icon svg,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-left ._risiko ._risiko-icon svg {
    width: 100%;
    height: 100%;
}

._ctn ._popup-manage ._manage-inner ._manage-list ._list-inner ._inner-left ._rang ._rang-text,
._ctn ._popup-manage ._manage-inner ._manage-list ._list-inner ._inner-left ._beigetreten ._beigetreten-text,
._ctn ._popup-manage ._manage-inner ._manage-list ._list-inner ._inner-left ._rechte ._rechte-text,
._ctn ._popup-manage ._manage-inner ._manage-list ._list-inner ._inner-left ._status ._status-text,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-left ._person ._person-text,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-left ._standort ._standort-text,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-left ._uhrzeit ._uhrzeit-text,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-left ._objekt ._objekt-text,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-left ._risiko ._risiko-text,
._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-inner ._inner-left ._person ._person-text,
._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-inner ._inner-left ._standort ._standort-text,
._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-inner ._inner-left ._uhrzeit ._uhrzeit-text,
._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-inner ._inner-left ._typ ._typ-text,
._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-inner ._inner-left ._status ._status-text {
    height: auto;
    width: auto;
}

._ctn ._popup-manage ._manage-inner ._manage-list ._list-inner ._inner-left ._rang ._rang-text span,
._ctn ._popup-manage ._manage-inner ._manage-list ._list-inner ._inner-left ._beigetreten ._beigetreten-text span,
._ctn ._popup-manage ._manage-inner ._manage-list ._list-inner ._inner-left ._rechte ._rechte-text span,
._ctn ._popup-manage ._manage-inner ._manage-list ._list-inner ._inner-left ._status ._status-text span,
._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-inner ._inner-left ._person ._person-text span,
._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-inner ._inner-left ._standort ._standort-text span,
._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-inner ._inner-left ._uhrzeit ._uhrzeit-text span,
._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-inner ._inner-left ._typ ._typ-text span,
._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-inner ._inner-left ._status ._status-text span,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-left ._person ._person-text span,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-left ._standort ._standort-text span,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-left ._uhrzeit ._uhrzeit-text span,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-left ._objekt ._objekt-text span,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-left ._risiko ._risiko-text span {
    color: var(--te-fg-3);
    font-size: var(--te-t-meta);
    font-weight: 400;
    line-height: normal;
}

._ctn ._popup-manage ._manage-inner ._manage-list ._list-inner ._inner-right {
    width: 7.9825rem;
    height: 100%;
    gap: 0.625rem;
}

._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-inner ._inner-right,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-right {
    width: auto;
    height: 100%;
    gap: 0.625rem;
}

._ctn ._popup-manage ._manage-inner ._manage-list ._list-inner ._inner-right ._rang-text,
._ctn ._popup-manage ._manage-inner ._manage-list ._list-inner ._inner-right ._beigetreten-text,
._ctn ._popup-manage ._manage-inner ._manage-list ._list-inner ._inner-right ._rechte-text,
._ctn ._popup-manage ._manage-inner ._manage-list ._list-inner ._inner-right ._status-text,
._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-inner ._inner-right ._person-text,
._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-inner ._inner-right ._standort-text,
._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-inner ._inner-right ._typ-text,
._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-inner ._inner-right ._uhrzeit-text,
._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-inner ._inner-right ._status-text,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-right ._person-text,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-right ._standort-text,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-right ._uhrzeit-text,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-right ._objekt-text,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-right ._risiko-text {
    height: 1.375rem;
    width: 100%;
}

._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-right ._input-text {
    height: 1.375rem;
}

._ctn ._popup-manage ._manage-inner ._manage-list ._list-inner ._inner-right ._rang-text span,
._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-inner ._inner-right ._person-text span,
._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-inner ._inner-right ._standort-text span,
._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-inner ._inner-right ._typ-text span,
._ctn ._popup-manage ._manage-inner ._manage-list ._list-inner ._inner-right ._rechte-text span,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-right ._person-text span,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-right ._standort-text span,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-right ._objekt-text span,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-right ._input-text span {
    color: var(--te-fg);
    font-size: var(--te-t-body);
    font-weight: 400;
    line-height: normal;
}

._ctn ._popup-manage ._manage-inner ._manage-list ._list-inner ._inner-right ._beigetreten-text,
._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-inner ._inner-right ._uhrzeit-text,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-right ._uhrzeit-text {
    width: auto;
}

._ctn ._popup-manage ._manage-inner ._manage-list ._list-inner ._inner-right ._rechte-text,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-right ._objekt-text {
    width: auto;
    gap: 0.3125rem;
}

._ctn ._popup-manage ._manage-inner ._manage-list ._list-inner ._inner-right ._rechte-text ._text-arrow {
    width: 0.875rem;
    height: 0.875rem;
}

._ctn ._popup-manage ._manage-inner ._manage-list ._list-inner ._inner-right ._rechte-text ._text-arrow svg {
    width: 100%;
    height: 100%;
}

._ctn ._popup-manage.shortpop ._manage-inner ._manage-list ._list-inner ._inner-right ._rechte-text ._text-arrow {
    transform: rotate(180deg);
}

._ctn ._popup-manage ._manage-inner ._manage-list ._list-inner ._inner-right ._rechte-text ._text-span,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-right ._objekt-text ._text-span {
    height: auto;
    width: auto;
}

._ctn ._popup-manage ._manage-inner ._manage-list ._list-inner ._inner-right ._status-text,
._ctn ._popup-alarm ._alarm-inner ._alarm-list ._list-inner ._inner-right ._status-text,
._ctn ._popup-rental ._rental-inner ._rental-list ._list-inner ._inner-right ._risiko-text {
    width: auto;
}

._ctn ._popup-manage ._manage-inner ._rechte-edit {
    width: 100%;
    height: 1.375rem;
}

._ctn ._popup-manage.shortpop ._manage-inner ._rechte-edit {
    display: none !important;
}

._ctn ._popup-manage ._manage-inner ._rechte-edit ._owner,
._ctn ._popup-manage ._manage-inner ._rechte-edit ._keyplus,
._ctn ._popup-manage ._manage-inner ._rechte-edit ._key {
    width: auto;
    height: 100%;
    gap: 0.4375rem;
}

._ctn ._popup-manage ._manage-inner ._rechte-edit ._owner ._owner-text,
._ctn ._popup-manage ._manage-inner ._rechte-edit ._keyplus ._keyplus-text,
._ctn ._popup-manage ._manage-inner ._rechte-edit ._key ._key-text,
._ctn ._agent-ctn ._agentmain ._right-boxes ._readyobj-list ._readyobj-item ._info-checkboxes ._rental-box ._rental-text,
._ctn ._agent-ctn ._agentmain ._right-boxes ._readyobj-list ._readyobj-item ._info-checkboxes ._sell-box ._sell-text {
    height: auto;
    width: auto;
}

._ctn ._popup-manage ._manage-inner ._rechte-edit ._owner ._owner-text span,
._ctn ._popup-manage ._manage-inner ._rechte-edit ._keyplus ._keyplus-text span,
._ctn ._popup-manage ._manage-inner ._rechte-edit ._key ._key-text span,
._ctn ._agent-ctn ._agentmain ._right-boxes ._readyobj-list ._readyobj-item ._info-checkboxes ._rental-box ._rental-text span,
._ctn ._agent-ctn ._agentmain ._right-boxes ._readyobj-list ._readyobj-item ._info-checkboxes ._sell-box ._sell-text span {
    color: var(--te-fg);
    font-size: var(--te-t-meta);
    font-weight: 400;
    line-height: normal;
}

._ctn ._popup-manage ._manage-inner ._rechte-stroke {
    width: 100%;
    height: 1px;
    background: var(--te-line-soft);
    flex-shrink: 0;
}

._ctn ._popup-manage.shortpop ._manage-inner ._rechte-stroke {
    display: none !important;
}

._ctn ._popup-manage ._manage-inner ._popup-btns,
._ctn ._popup-rental ._rental-inner ._popup-btns,
._ctn ._popup-alarm ._alarm-inner ._alarm-popup-btns {
    height: auto;
    gap: 0.625rem;
}

._ctn ._popup-rental ._rental-inner ._popup-btns ._viewing-row {
    width: 100%;
    height: auto;
    justify-content: space-between;
}

._ctn ._popup-rental ._rental-inner ._popup-btns ._viewing-join {
    cursor: pointer;
}

._ctn ._popup-rental ._rental-inner ._popup-btns ._viewing-row span {
    color: var(--te-fg-3);
    font-size: var(--te-t-body);
}

._ctn ._popup-manage.shortpop ._manage-inner ._popup-btns ._save-btn,
._ctn ._popup-rental.remove ._rental-inner ._popup-btns ._save-btn,
._ctn ._popup-rental ._rental-inner ._popup-btns ._remove-btn {
    display: none !important;
}

._ctn ._popup-rental.remove ._rental-inner ._popup-btns ._remove-btn {
    display: flex !important;
}

._ctn ._popup-rental.remove ._rental-inner ._inner-right ._input-text {
    display: none !important;
}

._ctn ._popup-rental ._rental-inner ._inner-right ._input-text,
._ctn ._popup-rental.remove ._rental-inner ._inner-right ._person-text {
    display: flex !important;
}

._ctn ._popup-rental ._rental-inner ._inner-right ._person-text {
    display: none !important;
}

._ctn ._popup-access ._access-inner {
    width: 100%;
    gap: 1.1875rem;
}

._ctn ._popup-access ._access-inner ._access-header {
    height: 2rem;
}

._ctn ._popup-access ._access-inner ._access-header ._header-left {
    width: auto;
    height: 100%;
    gap: 0.625rem;
}

._ctn ._popup-access ._access-inner ._access-header ._header-left ._left-icon {
    width: 2rem;
    height: 2rem;
}

._ctn ._popup-access ._access-inner ._access-header ._header-left ._left-icon svg {
    width: 100%;
    height: 100%;
}

._ctn ._popup-access ._access-inner ._access-header ._header-left ._left-text {
    height: auto;
    width: auto;
}

._ctn ._popup-access ._access-inner ._access-header ._header-left ._left-text span {
    color: var(--te-fg);
    font-size: var(--te-t-h3);
    font-weight: 500;
    line-height: normal;
    font-family: var(--te-font-display);
    letter-spacing: var(--te-ls-h3);
}

._ctn ._popup-access ._access-inner ._access-header ._header-right {
    width: auto;
}

._ctn ._popup-access ._access-inner ._access-text {
    width: 100%;
    height: 0.8125rem;
    gap: 0.625rem;
}

._ctn ._popup-access ._access-inner ._access-text ._text-circle {
    width: 0.8125rem;
    height: 0.8125rem;
}

._ctn ._popup-access ._access-inner ._access-text ._text-circle svg {
    width: 100%;
    height: 100%;
}

._ctn ._popup-access ._access-inner ._access-text ._text-span {
    height: auto;
    width: auto;
}

._ctn ._popup-access ._access-inner ._access-text ._text-span span {
    color: var(--te-fg-3);
    font-size: var(--te-t-meta);
    font-weight: 400;
    line-height: 1.35;
}

._ctn ._popup-access ._access-inner ._access-stroke {
    width: 100%;
    height: 1px;
    background: var(--te-line-soft);
    flex-shrink: 0;
}

._ctn ._popup-access ._access-inner ._access-list {
    height: auto;
    gap: var(--te-s4);
}

._ctn ._popup-access ._access-inner ._access-list ._access-key {
    height: 3.25rem;
    padding: 0.625rem;
    border-radius: var(--te-r-chip);
    background: var(--hs-row);
}

._ctn ._popup-access ._access-inner ._access-list ._access-playername ._playername-left,
._ctn ._popup-access ._access-inner ._access-list ._access-key ._key-left {
    width: auto;
    height: 100%;
    gap: 0.625rem;
}

._ctn ._popup-access ._access-inner ._access-list ._access-playername ._playername-left ._left-stroke,
._ctn ._popup-access ._access-inner ._access-list ._access-key ._key-left ._left-stroke {
    width: auto;
    height: 100%;
    gap: 0.125rem;
}

._ctn ._popup-access ._access-inner ._access-list ._access-playername ._playername-left ._left-stroke ._stroke,
._ctn ._popup-access ._access-inner ._access-list ._access-key ._key-left ._left-stroke ._stroke {
    width: 1px;
    height: 100%;
    background: var(--te-line-hard);
}

._ctn ._popup-access ._access-inner ._access-list ._access-playername ._playername-left ._left-stroke ._strokeblur,
._ctn ._popup-access ._access-inner ._access-list ._access-key ._key-left ._left-stroke ._strokeblur {
    width: 0.5rem;
    height: 100%;
}

._ctn ._popup-access ._access-inner ._access-list ._access-playername ._playername-left ._left-icon,
._ctn ._popup-access ._access-inner ._access-list ._access-key ._key-left ._left-icon {
    width: 2rem;
    height: 2rem;
}

._ctn ._popup-access ._access-inner ._access-list ._access-playername ._playername-left ._left-icon svg,
._ctn ._popup-access ._access-inner ._access-list ._access-key ._key-left ._left-icon svg {
    width: 100%;
    height: 100%;
}

._ctn ._popup-access ._access-inner ._access-list ._access-playername ._playername-left ._left-search {
    height: auto;
    width: 10.3125rem;
}

._ctn ._popup-access ._access-inner ._access-list ._access-key ._key-left ._left-text {
    height: auto;
    width: auto;
    gap: 0.625rem;
}

._ctn ._popup-access ._access-inner ._access-list ._access-key ._key-left ._left-text ._text-arrow {
    width: 0.875rem;
    height: 0.875rem;
}

._ctn ._popup-access ._access-inner ._access-list ._access-key ._key-left ._left-text ._text-arrow svg {
    width: 100%;
    height: 100%;
}

._ctn ._popup-access ._access-inner ._access-list ._access-key ._key-left ._left-text ._text-span {
    height: auto;
    width: auto;
}

._ctn ._popup-access ._access-inner ._access-list ._access-key ._key-left ._left-text ._text-span span {
    color: var(--te-fg);
    font-size: var(--te-t-body);
    font-weight: 400;
    line-height: normal;
}

._ctn ._popup-access ._access-inner ._access-list ._access-playername ._playername-right,
._ctn ._popup-access ._access-inner ._access-list ._access-key ._key-right {
    width: 0.875rem;
    height: 0.875rem;
}

._ctn ._popup-access ._access-inner ._access-list ._access-playername ._playername-right svg,
._ctn ._popup-access ._access-inner ._access-list ._access-key ._key-right svg {
    width: 100%;
    height: 100%;
}

/* ============================================================================
   COMPONENTS
   Fitting the system components into the existing markup. No .te
   component is redefined here; every rule hangs on its own hs class or
   on a class of the existing markup.
   ============================================================================ */

/* --- Panel ---------------------------------------------------------------- */
/* The window is opened by key, often several times per session: only a
   short fade, no movement (chapter 06). It hangs on v-if, so the animation
   runs exactly once on mount. */
.hs-panel {
    animation: hs-fade 120ms ease;
    /* body.te inherits the body text line height (1.6). The rows and
       blocks of this interface have fixed heights and are built for about
       17.5px per text line; with 1.6 every two-line entry would outgrow its
       row. 1.35 is the line height the system uses for labels and
       sublines, and gives exactly that size at 13px. Body text explicitly
       gets 1.6 back below. */
    line-height: 1.35;
}
/* Letter text is body text and the letter grows with its content. */
.hs-panel ._mail-item ._message-text { line-height: var(--te-lh-body); }
@keyframes hs-fade { from { opacity: 0; } to { opacity: 1; } }

/* Existing icons draw in currentColor. Muted at rest. */
.hs-panel svg { color: var(--te-fg-3); }
.hs-panel .te-btn svg,
.hs-panel .te-tab svg,
.hs-panel .te-status svg { color: inherit; }

/* --- Header --------------------------------------------------------------- */
/* The header reaches the panel edge so the scale sits where it belongs.
   The negative margins cancel the panel's padding, the header's own
   padding puts the content back in the same place as before. */
.hs-panel > .hs-masthead {
    width: auto;
    height: 6.5628rem;
    align-self: stretch;
    margin: -1.8756rem -1.8756rem -0.75rem;
    padding: 1.8756rem 1.8756rem 0.75rem;
    gap: 0;
}
.hs-masthead ._title-icon svg { color: var(--te-fg-2); }
.hs-masthead ._categorydot svg { color: var(--te-fg-4); }

/* --- Tabs ----------------------------------------------------------------- */
.hs-panel .hs-tabs { height: auto; gap: 3px; }
/* Five tabs share a fixed-width header row with the title and close button.
   Padding and font size are therefore one step tighter than on .te-tab. */
.hs-panel .hs-tab {
    height: 2.625rem;
    padding: 0 0.5rem 0 0.375rem;
    gap: 0.375rem;
}
/* The active tab marks the selection itself; the stroke on the left is not needed. */
.hs-tab > [class*="-stroke"] { display: none; }
.hs-tab h1 {
    font-family: var(--te-font);
    font-size: var(--te-t-caps);
    font-weight: var(--te-w-body);
    line-height: 1.2;
    color: var(--te-fg-3);
}
.hs-tab span {
    font-size: var(--te-t-meta);
    font-weight: var(--te-w-ui);
    line-height: 1.25;
}

/* --- Labels in sentence case ---------------------------------------------- */
/* The record keys are typed in capitals in the markup. Capitals are a
   register of their own in the system (status chip, table header), a label
   is in sentence case. The text stays unchanged, only the rendering
   changes: all lowercase, first letter uppercase. Applies only to labels
   of a single word or with lowercase after the first word; rows that
   contain names are excluded. */
.hs-tab h1,
.hs-panel ._payment-left > div > [class$="-text"],
.hs-panel ._bs-header ._left-text h1,
.hs-panel ._contract-inner ._list-left > div > [class$="-text"],
.hs-panel ._readyobj-item ._left-text h1,
.hs-panel .hs-modal ._inner-left > div > [class$="-text"] {
    text-transform: lowercase;
}
.hs-tab h1::first-letter,
.hs-panel ._payment-left > div > [class$="-text"]::first-letter,
.hs-panel ._bs-header ._left-text h1::first-letter,
.hs-panel ._contract-inner ._list-left > div > [class$="-text"]::first-letter,
.hs-panel ._readyobj-item ._left-text h1::first-letter,
.hs-panel .hs-modal ._inner-left > div > [class$="-text"]::first-letter {
    text-transform: uppercase;
}

/* --- Buttons -------------------------------------------------------------- */
/* Locked upgrade: the same state as .te-item.is-disabled. The element
   is a div and does not know :disabled. */
.hs-panel .te-btn.deactivated { opacity: .5; cursor: not-allowed; transform: none; }
.hs-panel .te-btn--icon { flex-shrink: 0; }
/* The action of a row (residents, realtor cards). The floor keeps it easy to hit on short screens, where the
   root size shrinks. */
.hs-panel .hs-rowbtn { min-width: 32px; min-height: 32px; }
.hs-panel .hs-rowbtn .hs-icon,
.hs-panel .hs-rowbtn .hs-icon > svg { width: 1.125rem; height: 1.125rem; }

/* --- States --------------------------------------------------------------- */
/* The chips sit in rows with a fixed height of 1.375rem. The inherited
   body text line height (1.6) would make them grow beyond it. */
.hs-panel .te-status { line-height: 1.25; flex-shrink: 0; }
/* Online is not a success and stays neutral. The brighter dot tells it
   apart from offline at a glance. */
.hs-panel .te-status.online .te-status__dot { background: var(--te-fg); }
.hs-panel ._kaution-right .te-status { height: 100%; }
.hs-panel ._contract-inner ._list-left span { white-space: nowrap; }
.hs-panel ._contract-inner ._list-left [class$="-icon"] { flex-shrink: 0; }

/* Address and lock state sit on the photo of the house. Opaque
   surface so the text does not depend on the image. */
.hs-panel .hs-on-photo {
    background: var(--te-panel);
    border: 1px solid var(--te-line-hard);
    border-radius: var(--te-r-chip);
}
.hs-panel ._housing-address {
    height: 1.8756rem;
    padding: 0 0.625rem;
    gap: 0.375rem;
}
.hs-panel ._housing-address ._address-text span {
    font-family: var(--te-font);
    font-size: var(--te-t-meta);
    font-weight: var(--te-w-ui);
    line-height: 1.2;
    color: var(--te-fg);
}
.hs-panel ._object-status { padding-left: 0.5rem; }

/* The key column was as wide as its longest word in capitals. In
   sentence case it would be narrower and the values would shift left. */
.hs-panel ._payment ._payment-left { min-width: 6.75rem; }

.hs-panel ._payment-none {
    padding-left: 0.625rem;
    border-left: 1px solid var(--te-line-hard);
    color: var(--te-fg-3);
    font-size: var(--te-t-body);
}

/* Payment method is a category, not a state: text instead of a chip. */
.hs-panel ._payment-right ._zahlart-text span {
    font-family: var(--te-font);
    font-size: var(--te-t-body);
    line-height: 1.2;
    color: var(--te-fg-2);
}
/* Alarm stages: chance and price as a quiet secondary detail */
.hs-panel ._alarm-stages ._stages-list [class*="-right"] span {
    font-size: var(--te-t-meta);
    line-height: 1.2;
    color: var(--te-fg-3);
}
.hs-panel ._alarm-stages ._stages-list > div:not(.deactivated) ._left-circle { background: var(--te-fg); }

/* --- Fields --------------------------------------------------------------- */
/* Search row and player ID keep the height and padding of their row. */
.hs-panel .hs-field--row { height: 3.25rem; padding: 0.625rem; }
.hs-panel .hs-field--row input { width: 100%; height: 100%; }
.hs-panel .hs-field--sm { height: 1.5rem; padding: 0 0.5rem; gap: 0.375rem; }
.hs-panel .hs-field--sm input { width: 5.5rem; flex: 0 1 auto; }
.hs-panel ._agent-ctn .hs-field--sm input { width: 9rem; }
/* Player ID in the object popup: fixed width, so with long values the
   key column does not shrink and the values do not shift left. */
.hs-panel ._inner-right .hs-field--sm { width: 7.3125rem; }
.hs-panel ._inner-right .hs-field--sm input { width: 100%; }
.hs-panel ._rental-list ._inner-left { min-width: 6.25rem; }
.hs-panel .te-field input:disabled { color: var(--te-fg-3); cursor: not-allowed; }

/* Number input without a wrapping element */
.hs-panel .hs-input {
    width: 5.4rem;
    height: 1.75rem;
    padding: 0 0.375rem;
    text-align: center;
    font-family: var(--te-mono);
    font-variant-numeric: tabular-nums;
    font-size: var(--te-t-body);
    color: var(--te-fg);
    caret-color: var(--te-accent-hi);
    background: var(--te-sunk);
    border: 1px solid var(--te-line);
    border-radius: var(--te-r-ctrl);
    box-shadow: var(--te-shadow-sunk);
    outline: none;
    user-select: text;
}
.hs-panel .hs-input:focus {
    border-color: var(--te-line-hard);
    box-shadow: var(--te-shadow-sunk), 0 0 0 3px rgba(255, 255, 255, .08);
}
.hs-panel .hs-input::placeholder { color: var(--te-fg-3); }

/* Select list. The system has no select component; without a rule of our
   own the browser draws its light default list. Surface and border use the
   tokens of .te-field. The arrow is built from two gradients so it rests
   on a token instead of an image file with a fixed color. */
.hs-panel .hs-select {
    height: 1.5rem;
    padding: 0 1.5rem 0 0.5rem;
    -webkit-appearance: none;
    appearance: none;
    font-family: var(--te-font);
    font-size: var(--te-t-meta);
    font-weight: var(--te-w-ui);
    color: var(--te-fg-2);
    background-color: var(--te-sunk);
    background-image:
        linear-gradient(45deg, transparent 50%, var(--te-fg-3) 50%),
        linear-gradient(135deg, var(--te-fg-3) 50%, transparent 50%);
    background-size: 4px 4px;
    background-position: calc(100% - 12px) 55%, calc(100% - 8px) 55%;
    background-repeat: no-repeat;
    border: 1px solid var(--te-line);
    border-radius: var(--te-r-ctrl);
    box-shadow: var(--te-shadow-sunk);
    outline: none;
    cursor: pointer;
}
.hs-panel .hs-select:focus {
    border-color: var(--te-line-hard);
    box-shadow: var(--te-shadow-sunk), 0 0 0 3px rgba(255, 255, 255, .08);
}
.hs-panel .hs-select option { background: var(--te-pop); color: var(--te-fg); }

/* Checkbox. The system has no component for this either. Neutral like any
   selection: filled mark in chalk, no accent.
   The input fills the whole box and so stays clickable across its full
   area. It carries the mark as its background and is transparent when
   unchecked; checking only changes the opacity. */
.hs-panel ._owner-checkbox,
.hs-panel ._keyplus-checkbox,
.hs-panel ._key-checkbox,
.hs-panel ._rental-check,
.hs-panel ._sell-check,
.hs-panel ._join-check {
    width: 1.375rem;
    height: 1.375rem;
    flex-shrink: 0;
    border-radius: var(--te-r-chip);
    background: var(--te-sunk);
    border: 1px solid var(--te-fg-3);
    box-shadow: var(--te-shadow-sunk);
}
.hs-panel ._owner-checkbox:focus-within,
.hs-panel ._keyplus-checkbox:focus-within,
.hs-panel ._key-checkbox:focus-within,
.hs-panel ._rental-check:focus-within,
.hs-panel ._sell-check:focus-within,
.hs-panel ._join-check:focus-within {
    border-color: var(--te-fg);
    box-shadow: var(--te-shadow-sunk), 0 0 0 3px rgba(255, 255, 255, .08);
}
.hs-panel ._owner-checkbox input,
.hs-panel ._keyplus-checkbox input,
.hs-panel ._key-checkbox input,
.hs-panel ._rental-check input,
.hs-panel ._sell-check input,
.hs-panel ._join-check input {
    display: block;
    width: 100%;
    height: 100%;
    -webkit-appearance: none;
    appearance: none;
    background: linear-gradient(var(--te-fg-2), var(--te-fg-2)) center / 0.625rem 0.625rem no-repeat;
    border: none;
    border-radius: inherit;
    outline: none;
    cursor: pointer;
    opacity: 0;
    transition: opacity var(--te-fast) ease;
}
.hs-panel ._owner-checkbox input:checked,
.hs-panel ._keyplus-checkbox input:checked,
.hs-panel ._key-checkbox input:checked,
.hs-panel ._rental-check input:checked,
.hs-panel ._sell-check input:checked,
.hs-panel ._join-check input:checked {
    opacity: 1;
}

/* Storage page: choice between the two storages and the note where the chosen one is. */
.hs-panel .hs-storebar { gap: var(--te-s3); }
.hs-panel .hs-storebar__move { gap: var(--te-s2); }
.hs-panel .hs-storenote { color: var(--te-fg-3); font-size: var(--te-t-meta); line-height: 1.4; }
.hs-panel ._header-btns .deactivated { opacity: 0.5; cursor: not-allowed; }

/* The rights of a key: one checkbox per row, next to it the name and what it opens. */
.hs-panel .hs-rights { gap: var(--te-s3); }
.hs-panel .hs-right { gap: var(--te-s3); width: 100%; cursor: pointer; }
.hs-panel .hs-right.is-locked { cursor: not-allowed; opacity: .5; }
.hs-panel .hs-right.is-locked input { cursor: not-allowed; }
.hs-panel .hs-right__text { gap: 2px; min-width: 0; }
.hs-panel .hs-right__label { color: var(--te-fg); font-size: var(--te-t-ui); font-weight: var(--te-w-ui); line-height: var(--te-lh-ui); }
.hs-panel .hs-right__hint { color: var(--te-fg-3); font-size: var(--te-t-meta); line-height: 1.35; }

/* Fields on the contract: a line instead of a box, like on a paper form */
.hs-panel ._contract-agent input {
    border: 0;
    border-bottom: 1px dashed var(--te-line-hard);
    caret-color: var(--te-accent-hi);
    outline: none;
    user-select: text;
    font-family: var(--te-mono);
    font-variant-numeric: tabular-nums;
}
.hs-panel ._contract-agent ._with-unit { display: flex; align-items: baseline; gap: 0.375rem; }
.hs-panel ._contract-agent ._with-unit input { width: 5.5rem; }
.hs-panel ._contract-agent input:focus { border-bottom: 1px solid var(--te-fg-2); }

/* --- Doorbell nameplate selection ----------------------------------------- */
/* Selection is neutral: ring and full opacity, no accent. */
.hs-panel ._choice-right > .is-selected,
.hs-panel ._color-right > .is-selected {
    box-shadow: inset 0 0 0 1px var(--te-fg-2);
}
.hs-panel ._choice-right > .is-selected svg { color: var(--te-fg); }

/* --- Agent key figures ---------------------------------------------------- */
/* Five values of equal rank. No lead figure and no tile row: a flat row,
   the values separated by hairlines, on a shared mesh surface
   (chapter 05, .te-stats). */
.hs-panel ._agent-dashboard ._dash-card {
    flex: 1;
    height: 100%;
    gap: 0.3125rem;
    padding: 0 0.75rem;
    justify-content: center;
}
.hs-panel ._agent-dashboard ._dash-card + ._dash-card { border-left: 1px solid var(--te-line-soft); }
.hs-panel ._agent-dashboard ._dash-card:first-child { padding-left: 0; }
.hs-panel ._agent-dashboard ._dash-card h1 {
    font-family: var(--te-font);
    font-size: var(--te-t-meta);
    font-weight: var(--te-w-body);
    line-height: 1.35;
    color: var(--te-fg-3);
    white-space: nowrap;
}
/* Values in the display face with tabular figures, like .te-stat__value */
.hs-panel ._agent-dashboard ._dash-card span {
    font-family: var(--te-font-display);
    font-variant-numeric: tabular-nums;
    font-size: var(--te-t-h2);
    font-weight: var(--te-w-title);
    line-height: 1.15;
    letter-spacing: var(--te-ls-h2);
    color: var(--te-fg);
}
/* Overdue rents are a state that calls for action. Commission and
   income stay white: a balance is not a success. */
.hs-panel ._agent-dashboard ._dash-card span._dash-bad { color: var(--te-bad); }

/* --- Member list ---------------------------------------------------------- */
/* As .te-btn--sm the invite button is 3px taller than the old one, the row
   above it 4px. The spacing before it takes exactly that back, so the button
   ends in the same place in the list as before. */
.hs-panel ._manage-ctn ._no-entry { margin-top: 5.8125rem; }

/* --- Mailbox -------------------------------------------------------------- */
/* The three dots on the letter have no function; icon at rest. The former
   rule for it relied on :has() and applied depending on the Chromium version. */
.hs-panel ._mail-item ._right-btn svg { color: var(--te-fg-4); }

/* --- Member list table header --------------------------------------------- */
.hs-panel ._manage-search ._filter span {
    letter-spacing: var(--te-ls-caps);
    text-transform: uppercase;
}
.hs-panel ._manage-search ._filter svg { color: var(--te-fg-4); }

/* --- Popups --------------------------------------------------------------- */
/* The outer shell is the scrim, the inner card the modal. The scrim takes
   no clicks: whatever lay behind the popup stayed usable so far, and the
   new look should not change that. */
.hs-panel > .hs-scrim {
    pointer-events: none;
    animation: hs-fade var(--te-enter) ease;
}
.hs-panel .hs-scrim .hs-modal {
    pointer-events: auto;
    width: 22.9375rem;
    min-height: 20.1875rem;
    padding: 1.25rem;
    animation: hs-modal-in var(--te-enter) var(--te-ease-out);
}
/* Enter from the center, never from scale(0). The popup hangs on v-show: the
   animation starts as soon as display switches back from none. The exit is
   instant and thus faster than the enter. */
@keyframes hs-modal-in {
    from { opacity: 0; transform: scale(.96); }
    to { opacity: 1; transform: scale(1); }
}

/* Reduced motion: the popup only fades, it does not scale. */
@media (prefers-reduced-motion: reduce) {
    .hs-panel .hs-scrim .hs-modal { animation-name: hs-fade; }
}

/* --- House upkeep --------------------------------------------------------- */
/* The "Upkeep" page. Cards, chips, buttons and type come from the system;
   only the arrangement lives here. */
.hs-panel .up-body {
    display: flex;
    flex-direction: column;
    gap: 0.75rem;
    width: 100%;
    flex: 1;
    min-height: 0;
    overflow-y: auto;
}

.hs-panel .up-none {
    padding-left: 0.625rem;
    border-left: 1px solid var(--te-line-hard);
}

.hs-panel .up-card {
    display: flex;
    flex-direction: column;
    gap: 0.625rem;
    flex: 1 1 0;
    min-width: 0;
    padding: 0.875rem;
    border-radius: var(--te-r-ctrl);
    background: var(--te-pop);
    box-shadow: inset 0 0 0 1px var(--te-line);
}

.hs-panel .up-body > .up-card { flex: 0 0 auto; }

.hs-panel .up-card__head {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 0.625rem;
}

.hs-panel .up-pair {
    display: flex;
    gap: 0.75rem;
    flex-shrink: 0;
}

.hs-panel .up-actions {
    display: flex;
    flex-wrap: wrap;
    gap: 0.5rem;
    margin-top: auto;
}

/* The condition is the single lead figure of the page. */
.hs-panel .up-state {
    flex-direction: row;
    align-items: center;
    gap: 1.25rem;
}

.hs-panel .up-state__figure {
    display: flex;
    align-items: baseline;
    flex-shrink: 0;
    min-width: 5.5rem;
    color: var(--te-fg);
    font-family: var(--te-font-display);
    font-size: var(--te-t-figure);
    font-weight: var(--te-w-figure);
    line-height: 1;
    letter-spacing: var(--te-ls-figure);
}

.hs-panel .up-state__figure .te-num { font-family: inherit; }

.hs-panel .up-state__unit {
    margin-left: 0.2rem;
    color: var(--te-fg-3);
    font-size: var(--te-t-h2);
    letter-spacing: 0;
}

.hs-panel .up-state__side {
    display: flex;
    flex-direction: column;
    gap: 0.4rem;
    flex: 1;
    min-width: 0;
}

/* The fill is full width and gets scaled down: only transform is animated. */
.hs-panel .up-gauge {
    position: relative;
    height: 6px;
    border-radius: 999px;
    overflow: hidden;
    background: var(--te-gauge-track);
}

.hs-panel .up-gauge i {
    position: absolute;
    top: 0;
    right: 0;
    bottom: 0;
    left: 0;
    border-radius: 999px;
    background: var(--te-gauge-ok);
    transform-origin: left center;
    transition: transform var(--te-slow) var(--te-ease-out);
}

.hs-panel .up-gauge i.is-warn { background: var(--te-gauge-warn); }
.hs-panel .up-gauge i.is-crit { background: var(--te-gauge-crit); }

.hs-panel .up-standing {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 0.75rem;
    padding-top: 0.625rem;
    border-top: 1px solid var(--te-line-soft);
}

.hs-panel .up-standing__text {
    display: flex;
    flex-direction: column;
    gap: 0.15rem;
    min-width: 0;
}

.hs-panel .up-body .te-btn:disabled { opacity: .5; cursor: default; }
</style>
