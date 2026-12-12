function phoneToE164(value){const digits=String(value).replace(/\D/g,"");if(digits.length===10||digits.length===11)return "+55"+digits;if(digits.startsWith("55")&&(digits.length===12||digits.length===13))return "+"+digits;throw new Error("Informe um telefone brasileiro com DDD.");}
function formatBrazilPhone(value){let digits=String(value).replace(/\D/g,"");if(digits.startsWith("55")&&digits.length>=12)digits=digits.slice(2);digits=digits.slice(0,11);const area=digits.slice(0,2),number=digits.slice(2);if(!digits)return "";if(digits.length<=2)return "("+area;if(digits.length<=6)return "("+area+") "+number;if(digits.length<=10)return "("+area+") "+number.slice(0,4)+"-"+number.slice(4);return "("+area+") "+number.slice(0,5)+"-"+number.slice(5)}
function setupPhoneMask(input){if(!input)return;input.type="tel";input.inputMode="numeric";input.maxLength=15;input.placeholder="(99) 99999-9999";input.value=formatBrazilPhone(input.value);input.addEventListener("input",()=>{input.value=formatBrazilPhone(input.value)});}
let products=[];
let activeCategory="Todos";
const grid=document.querySelector("#product-grid");
const search=document.querySelector("#product-search");
const productModal=document.querySelector("#product-modal");
const authModal=document.querySelector("#auth-modal");
const authForm=document.querySelector("#auth-form");
setupPhoneMask(authForm.elements.phone);
let selectedProduct=null;
const escapeHtml=value=>String(value??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
const money=value=>Number(value||0).toLocaleString("pt-BR",{style:"currency",currency:"BRL"});
const productVariants=p=>(p.variants||[]).filter(v=>v.is_active).sort((x,y)=>(x.sort_order||0)-(y.sort_order||0));
const productStartingPrice=p=>Math.min(...productVariants(p).map(v=>Number(v.price)));
function renderCategoryFilters(){
 const categories=[...new Set(products.map(p=>p.category).filter(Boolean))].sort((x,y)=>x.localeCompare(y,"pt-BR"));
 const el=document.querySelector("#category-filters");
 el.innerHTML='<button class="filter-chip '+(activeCategory==="Todos"?"active":"")+'" data-category="Todos">Todos</button>'+categories.map(c=>'<button class="filter-chip '+(activeCategory===c?"active":"")+'" data-category="'+escapeHtml(c)+'">'+escapeHtml(c)+'</button>').join("")+'<span class="results-count" id="results-count">00 produtos</span>';
 el.querySelectorAll(".filter-chip").forEach(btn=>btn.addEventListener("click",()=>{activeCategory=btn.dataset.category;renderCategoryFilters();renderProducts()}));
}
async function loadCatalog(){
 const {data:rows,error}=await window.supabaseClient.from("products").select("*").eq("is_active",true).order("sort_order").order("name");
 if(error)throw error;
 const {data:vars,error:variantError}=await window.supabaseClient.from("product_variants").select("*").eq("is_active",true).order("sort_order").order("name");
 if(variantError)throw variantError;
 products=(rows||[]).map(p=>({...p,variants:(vars||[]).filter(v=>v.product_id===p.id)})).filter(p=>p.variants.length);
 renderCategoryFilters();renderProducts();
}
function renderProducts(){
 const q=search.value.trim().toLowerCase();
 const visible=products.filter(p=>(activeCategory==="Todos"||p.category===activeCategory)&&((p.name+" "+(p.description||"")+" "+productVariants(p).map(v=>v.name).join(" ")).toLowerCase().includes(q)));
 document.querySelector("#results-count").textContent=visible.length.toString().padStart(2,"0")+" produtos";
 grid.innerHTML=visible.length?visible.map(p=>{
  const vs=productVariants(p),first=vs[0],min=productStartingPrice(p);
  const art=p.image_url?'<img src="'+escapeHtml(p.image_url)+'" alt="'+escapeHtml(p.name)+'" loading="lazy">':'<div class="mini-vial"><div class="mini-cap"></div><div class="mini-neck"></div><div class="mini-label"><span class="mini-logo">BIOVIBE</span><span class="mini-sub">PEPTIDES</span><b class="mini-name">'+escapeHtml(p.name.toUpperCase())+'</b><strong class="mini-dose">'+escapeHtml(first.name)+'</strong><small class="mini-kind">BIOVIBE</small></div></div>';
  return '<article class="product-card" tabindex="0" role="button" aria-label="Ver detalhes de '+escapeHtml(p.name)+'" data-product="'+p.id+'"><div class="product-visual">'+art+'</div><div class="product-info"><span class="product-category">'+escapeHtml(p.category||"Produto")+'</span><h3>'+escapeHtml(p.name)+'</h3><p class="product-description">'+escapeHtml(p.description||"Confira as apresentações disponíveis.")+'</p><div class="product-bottom"><div class="product-price"><small>A partir de</small><strong>'+money(min)+'</strong></div><span class="view-details">Ver detalhes <b>↗</b></span></div></div></article>';
 }).join(""):'<div class="empty-state">'+(products.length?"Nenhum produto encontrado. Tente outra busca.":"Nenhum produto disponível no momento.")+'</div>';
 grid.querySelectorAll(".product-card").forEach(card=>{const open=()=>showProduct(card.dataset.product);card.addEventListener("click",open);card.addEventListener("keydown",e=>{if(e.key==="Enter"||e.key===" "){e.preventDefault();open()}})});
}
function showProduct(id){
 selectedProduct=products.find(p=>p.id===id);if(!selectedProduct)return;
 const vs=productVariants(selectedProduct);
 document.querySelector("#detail-name").textContent=selectedProduct.name;
 document.querySelector("#detail-vial-name").textContent=selectedProduct.name.toUpperCase();
 document.querySelector("#detail-vial-dose").textContent=vs.map(v=>v.name).join(" · ");
 document.querySelector("#detail-category").textContent=selectedProduct.category||"Produto";
 document.querySelector("#detail-description").textContent=selectedProduct.description||"Apresentações disponíveis:";
 document.querySelector("#detail-dose").textContent=vs.map(v=>v.name).join(", ");
 document.querySelector("#detail-price").textContent="A partir de "+money(productStartingPrice(selectedProduct));
 productModal.hidden=false;document.body.style.overflow="hidden";document.querySelector("#product-modal-close").focus();
}

let activeCategory="Todos";
const grid=document.querySelector("#product-grid");
const search=document.querySelector("#product-search");
const productModal=document.querySelector("#product-modal");
const authModal=document.querySelector("#auth-modal");
const authForm=document.querySelector("#auth-form");
setupPhoneMask(authForm.elements.phone);
let selectedProduct=null;
function renderProducts(){
 const q=search.value.trim().toLowerCase();
 const visible=products.filter(p=>(activeCategory==="Todos"||p.category===activeCategory)&&(p.name.toLowerCase().includes(q)||p.description.toLowerCase().includes(q)));
 document.querySelector("#results-count").textContent=visible.length.toString().padStart(2,"0")+" produtos";
 grid.innerHTML=visible.length?visible.map(p=>'<article class="product-card" tabindex="0" role="button" aria-label="Ver detalhes de '+p.name+'" data-product="'+p.name+'"><div class="product-visual">'+(p.badge?'<span class="product-badge">'+p.badge+'</span>':"")+'<div class="mini-vial"><div class="mini-cap"></div><div class="mini-neck"></div><div class="mini-label"><span class="mini-logo">BIOVIBE</span><span class="mini-sub">PEPTIDES</span><b class="mini-name">'+p.name.toUpperCase()+'</b><strong class="mini-dose">'+p.dose+'<small>MG</small></strong><small class="mini-kind">LYOPHILIZED POWDER</small></div></div></div><div class="product-info"><span class="product-category">'+p.category+'</span><h3>'+p.name+'</h3><p class="product-description">'+p.description+'</p><div class="product-bottom"><div class="product-price"><small>Valor demonstrativo</small><strong>'+p.price+'</strong></div><span class="view-details">Ver detalhes <b>↗</b></span></div></div></article>').join(""):'<div class="empty-state">Nenhum produto encontrado. Tente outra busca.</div>';
 grid.querySelectorAll(".product-card").forEach(card=>{
  const open=()=>showProduct(card.dataset.product);
  card.addEventListener("click",open);
  card.addEventListener("keydown",e=>{if(e.key==="Enter"||e.key===" "){e.preventDefault();open()}});
 });
}
function showProduct(name){
 selectedProduct=products.find(p=>p.name===name);
 if(!selectedProduct)return;
 document.querySelector("#detail-name").textContent=selectedProduct.name;
 document.querySelector("#detail-vial-name").textContent=selectedProduct.name.toUpperCase();
 document.querySelector("#detail-vial-dose").innerHTML=selectedProduct.dose+"<small>MG</small>";
 document.querySelector("#detail-category").textContent=selectedProduct.category;
 document.querySelector("#detail-description").textContent=selectedProduct.description;
 document.querySelector("#detail-dose").textContent=selectedProduct.dose+" mg";
 document.querySelector("#detail-price").textContent=selectedProduct.price;
 productModal.hidden=false;
 document.body.style.overflow="hidden";
 document.querySelector("#product-modal-close").focus();
}
function closeProduct(){productModal.hidden=true;document.body.style.overflow="";}
document.querySelector("#product-modal-close").addEventListener("click",closeProduct);
productModal.addEventListener("click",e=>{if(e.target===productModal)closeProduct()});
document.querySelector("#detail-interest").addEventListener("click",()=>{const name=selectedProduct?.name||"este produto";closeProduct();openAuth("register","Crie seu acesso para demonstrar interesse em "+name+".")});
search.addEventListener("input",renderProducts);
loadCatalog().catch(error=>{console.error("Falha ao carregar catálogo do Supabase:",error);grid.innerHTML='<div class="empty-state">Não foi possível carregar o catálogo. Atualize a página em instantes.</div>';});
let authMode="login";
function openAuth(mode,message=""){
 authMode=mode;
 const register=mode==="register";
 document.querySelector("#auth-title").textContent=register?"Crie sua conta":"Acesse sua conta";
 document.querySelector("#auth-description").textContent=register?"Cadastre-se para participar dos grupos Biovibe.":"Entre para acompanhar seus grupos e seleções.";
 authForm.elements.name.hidden=!register;
 authForm.elements.name.required=register;
 authForm.elements.password.autocomplete=register?"new-password":"current-password";
 document.querySelector("#auth-submit").innerHTML=(register?"Criar conta":"Entrar")+' <span>→</span>';
 document.querySelector("#auth-switch").innerHTML=register?'Já tem uma conta? <button type="button" data-switch="login">Entrar</button>':'Ainda não tem conta? <button type="button" data-switch="register">Criar conta</button>';
 document.querySelector("#demo-message").textContent=message;
 authModal.hidden=false;
 document.body.style.overflow="hidden";
}
function closeAuth(){authModal.hidden=true;document.body.style.overflow="";}
function goToParticipantArea(){window.location.assign(new URL("./cliente.html",document.baseURI).href)}document.querySelectorAll("[data-open-auth]").forEach(el=>el.addEventListener("click",e=>{e.preventDefault();openAuth(el.dataset.openAuth)}));
document.querySelector("#auth-modal .modal-close").addEventListener("click",closeAuth);
authModal.addEventListener("click",e=>{if(e.target===authModal)closeAuth()});
document.addEventListener("keydown",e=>{if(e.key==="Escape"){if(!productModal.hidden)closeProduct();else if(!authModal.hidden)closeAuth()}});
document.querySelector("#auth-switch").addEventListener("click",e=>{if(e.target.dataset.switch)openAuth(e.target.dataset.switch)});
authForm.addEventListener("submit",async e=>{e.preventDefault();const feedback=document.querySelector("#demo-message"),submit=document.querySelector("#auth-submit");submit.disabled=true;feedback.textContent="";try{const phone=phoneToE164(authForm.elements.phone.value),password=authForm.elements.password.value;if(authMode==="login"){const {error}=await window.supabaseClient.auth.signInWithPassword({phone,password});if(error)throw error;feedback.textContent="Login realizado. Abrindo sua área...";goToParticipantArea();return;}const fullName=authForm.elements.name.value.trim();if(fullName.length<3)throw new Error("Informe seu nome completo.");const {data,error}=await window.supabaseClient.auth.signUp({phone,password,options:{data:{full_name:fullName}}});if(error)throw error;if(!data.session){feedback.textContent="Cadastro criado, mas o Supabase não iniciou a sessão. Confira se a confirmação de telefone está desativada no provedor Phone.";return;}feedback.textContent="Conta criada com sucesso. Abrindo sua área...";goToParticipantArea();}catch(error){feedback.textContent=authErrorMessage(error);}finally{submit.disabled=false;}});
function authErrorMessage(error){const message=String(error?.message||"");if(/already registered|already exists/i.test(message))return "Este telefone já possui cadastro. Entre com sua senha.";if(/invalid login credentials/i.test(message))return "Telefone ou senha incorretos.";if(/password should be|at least/i.test(message))return "A senha não atende aos requisitos configurados.";if(/phone/i.test(message)&&/valid|format/i.test(message))return "Não foi possível validar o telefone. Confira o DDD e o número.";return message||"Não foi possível concluir a autenticação. Tente novamente.";}
document.querySelector(".menu-toggle").addEventListener("click",()=>{
 const nav=document.querySelector(".desktop-nav");
 const open=nav.style.display==="flex";
 nav.style.cssText=open?"":"display:flex;position:absolute;z-index:10;top:104px;left:12px;right:12px;padding:20px;background:white;border:1px solid #e4e9f0;border-radius:10px;box-shadow:0 12px 35px #061a3c22;flex-direction:column;gap:18px";
});
