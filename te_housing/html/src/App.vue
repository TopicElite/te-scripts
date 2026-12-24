<template>
  <HousingSys />
</template>

<script>
import HousingSys from './Housing.vue'

export default {
  components: {
    HousingSys: () => import('./Housing.vue'),
  }
}
</script>