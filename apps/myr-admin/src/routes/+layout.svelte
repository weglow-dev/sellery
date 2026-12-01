<script lang="ts">
	import '../app.css';

	let { children } = $props();
</script>

<svelte:head>
	<title>MYR Admin — 운영 콘솔</title>
</svelte:head>

{@render children()}
